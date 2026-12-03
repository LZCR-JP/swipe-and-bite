class SwipesController < ApplicationController
  CLOSED_MESSAGE = "Swiping has closed for this plan, so your latest answers weren't saved.".freeze
  ALREADY_SAVED_MESSAGE = "Your preferences were already saved.".freeze

  before_action :set_participant
  before_action :ensure_open

  def index
    selector = VibeCardSelector.new(@nomikai)
    selector.call
    @show_card_fallback_notice = selector.fallback?

    @cards = @nomikai.nomikai_vibe_cards.order(:position)
    @total_cards = @cards.count
    @completed_count = @participant.swipes.count

    return render plain: "No matching vibe cards available." if @total_cards.zero?

    @current_card, @next_card = @cards.where.not(
      id: @participant.swipes.select(:nomikai_vibe_card_id)
    ).includes(:vibe_card).limit(2).to_a

    return unless @current_card.nil? && @participant.completed_at.present?

    redirect_to completion_path, status: :see_other
  end

  def create
    @nomikai.with_lock do
      return redirect_to completion_path, status: :see_other, alert: CLOSED_MESSAGE unless @nomikai.collecting_swipes?

      return redirect_to completion_path, status: :see_other if @participant.reload.completed_at.present?

      card = @nomikai.nomikai_vibe_cards.find(
        params[:nomikai_vibe_card_id]
      )

      return head :unprocessable_entity unless ["true", "false"].include?(params[:liked].to_s)

      swipe = @participant.swipes.find_or_initialize_by(
        nomikai_vibe_card: card
      )

      swipe.liked = params[:liked] == "true"
      swipe.save!

      # The last swipe is not completion: dietary preferences must be submitted.
    end

    redirect_to participant_swipes_path(@participant.token),
                status: :see_other
  end

  def finish
    outcome = @nomikai.with_lock do
      @nomikai.reload
      @participant.reload

      if @participant.completed_at.present?
        :already_saved
      elsif !@nomikai.collecting_swipes?
        :closed
      elsif @nomikai.nomikai_vibe_cards.exists? &&
            !@nomikai.nomikai_vibe_cards.where.not(id: @participant.swipes.select(:nomikai_vibe_card_id)).exists?

        preferences = params.fetch(:participant, ActionController::Parameters.new).permit(
          :non_drinker,
          :other_restrictions,
          restrictions: [],
          available_times: []
        )

        restrictions = Array(preferences[:restrictions]) & Participant::DIETARY_RESTRICTIONS
        other = preferences[:other_restrictions].to_s.strip[0, 300]
        restrictions << "Other: #{other}" if other.present?

        schedule = {}

        if @nomikai.time_mode == "vote" && !@participant.host?
          slots = preferences[:available_times]
          next :invalid_schedule unless slots.is_a?(Array)

          slots = slots.reject(&:blank?).uniq
          next :invalid_schedule unless (slots - @nomikai.time_slots).empty?

          schedule = {
            available_times: slots.sort,
            time_vote_submitted_at: Time.current
          }
        end

        @participant.update!(
          **schedule,
          restrictions: restrictions,
          non_drinker: ActiveModel::Type::Boolean.new.cast(preferences[:non_drinker]) == true,
          completed_at: Time.current
        )

        :saved
      else
        :swipes_remaining
      end
    end

    case outcome
    when :saved
      flash[:scroll_to] = "crew" if @participant.host?
      redirect_to completion_path, status: :see_other
    when :already_saved
      redirect_to completion_path, status: :see_other, notice: ALREADY_SAVED_MESSAGE
    when :closed
      redirect_to completion_path, status: :see_other, alert: CLOSED_MESSAGE
    when :invalid_schedule
      head :unprocessable_entity
    else
      redirect_to participant_swipes_path(@participant.token), status: :see_other
    end
  end

  private

  def set_participant
    @participant = Participant.find_by!(
      token: params[:participant_token]
    )

    @nomikai = @participant.nomikai
    if @participant.host?
      return head :forbidden unless current_user && current_user.id == @nomikai.user_id
    elsif current_user && current_user.id == @nomikai.user_id
      return redirect_to nomikai_path(@nomikai), status: :see_other
    end
  end

  def completion_path
    @participant.host? ? nomikai_path(@nomikai) : participant_path(@participant.token)
  end

  def ensure_open
    return if @nomikai.collecting_swipes?

    # Writes are skipped here, so say so instead of silently dropping the guest's answers.
    # A completed guest lost nothing and gets the finish action's "already saved" handling.
    if action_name == "finish" && @participant.completed_at.present?
      redirect_to completion_path, status: :see_other, notice: ALREADY_SAVED_MESSAGE
    elsif request.post?
      redirect_to completion_path, status: :see_other, alert: CLOSED_MESSAGE
    else
      redirect_to completion_path, status: :see_other
    end
  end
end
