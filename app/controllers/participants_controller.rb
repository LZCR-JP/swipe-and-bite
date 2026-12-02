class ParticipantsController < ApplicationController
  # Code URLs are guessable in principle, so throttle lookups the same way /join does.
  rate_limit to: 10, within: 1.minute, only: %i[new create], if: -> { params[:code].present? },
             with: -> { redirect_to join_code_path, alert: "Too many attempts. Please wait a minute and try again." }

  before_action :set_entry_point, only: %i[new create]
  before_action :prevent_host_join, only: %i[new create]
  before_action :ensure_open, only: %i[new create]

  def new
    @participant = existing_participant
    return redirect_to resume_path(@participant) if @participant
  end

  def create
    @nomikai.with_lock do
      if @nomikai.accepting_participants?
        @invitation&.reload
        if @invitation&.accepted? && @invitation.participant
          @participant = @invitation.participant
        elsif !@invitation&.revoked?
          @participant = existing_participant
        end
        unless @participant || @invitation&.revoked?
          if participant_capacity_available?
            @participant = @nomikai.participants.create!(
              nickname: current_user ? current_user.name.to_s.strip.truncate(30) : guest_nickname,
              user: current_user,
              invitation: @invitation
            )
          else
            @join_error = "This plan is full. Ask the host for another plan."
          end
        end
      end
    end
    unless @participant
      message = @join_error || "This event is no longer accepting new teammates."
      status = @join_error ? :conflict : :forbidden
      return render_unavailable(message, status: status)
    end
    remember_guest(@participant) unless current_user
    redirect_to resume_path(@participant), status: :see_other
  end

  def show
    @participant = Participant.find_by!(token: params[:token])
    @nomikai = @participant.nomikai
    return redirect_to nomikai_path(@nomikai) if current_user && current_user.id == @nomikai.user_id
    return head :forbidden if @participant.host?

    # Polling safety net for the live dashboard. Answered before any Google lookup.
    if request.format.json?
      expires_now
      return render json: { signature: @nomikai.live_signature(:guests) }
    end
    @swipes = @participant.swipes.includes(nomikai_vibe_card: :vibe_card).order(:created_at)
    @liked_vibes = @swipes.filter_map { |swipe| swipe.nomikai_vibe_card.vibe_card.title if swipe.liked? }
    @passed_vibes = @swipes.filter_map { |swipe| swipe.nomikai_vibe_card.vibe_card.title unless swipe.liked? }
    @selected_candidate = @nomikai.candidates
                                  .includes(:venue)
                                  .find_by(selected: true)

    @selected_candidate = nil unless @nomikai.restaurant_feedback_open? || @nomikai.confirmed?

    @restaurant_details = {}
    if @selected_candidate
      venue = @selected_candidate.venue
      # Fetched per page view (including live refreshes); not cached yet.
      # Photo references and prices are used for this response, not persisted.
      @restaurant_details = GooglePlaceDetails.new(
        venue.google_place_id, include_photo: true, include_price_range: true
      ).call || {}
    end

    @candidate_vote = if @selected_candidate
                        @participant.candidate_votes.find_by(
                          candidate: @selected_candidate
                        )
                      end
  end

  def rsvp
    participant = Participant.find_by!(token: params[:token])
    return head :forbidden if participant.host?

    answer = params[:attendance].to_s
    return head :unprocessable_entity unless %w[attending declined].include?(answer)

    participant.nomikai.with_lock do
      # Only guests who were asked (attendance is set) can answer, and only on a confirmed plan.
      if participant.nomikai.confirmed? && participant.attendance.present?
        participant.update!(attendance: answer, attendance_responded_at: Time.current)
      end
    end

    redirect_to participant_path(participant.token), status: :see_other,
                                                     notice: "RSVP saved."
  end

  private

  # A teammate can arrive via a personal email invite, a join code, or the share link.
  def set_entry_point
    if params[:invite_token]
      set_from_invitation
    elsif params[:code]
      set_from_join_code
    else
      # Some share targets glue the share text onto the URL ("TOKEN Join my plan…"),
      # so keep only the leading token characters and redirect to the clean link.
      raw_token = params[:share_token].to_s
      token = raw_token[/\A[a-zA-Z0-9]+/]
      @nomikai = Nomikai.find_by!(share_token: token)
      @join_path = join_path(@nomikai.share_token)
      redirect_to @join_path if request.get? && token != raw_token
    end
  end

  def set_from_invitation
    @invitation = Invitation.find_by(token: params[:invite_token])

    if @invitation.nil? || @invitation.revoked?
      return render_unavailable(
        "This invite link is no longer valid. Ask your host to send a new one, or join with a code.",
        status: :not_found
      )
    end

    @nomikai = @invitation.nomikai
    if current_user && @nomikai.user_id == current_user.id
      return redirect_to nomikai_path(@nomikai), notice: "This is your plan."
    end

    if @invitation.accepted? && @invitation.participant
      return head :forbidden if @invitation.participant.host?

      return redirect_to resume_path(@invitation.participant)
    end
    @join_path = invite_path(@invitation.token)
  end

  def set_from_join_code
    @nomikai = Nomikai.find_by_join_code(params[:code])

    unless @nomikai
      return redirect_to join_code_path,
                         alert: "That code isn't valid anymore. Double-check it with your host."
    end

    @join_path = join_with_code_path(@nomikai.formatted_join_code)
  end

  def prevent_host_join
    return unless current_user && @nomikai.user_id == current_user.id

    redirect_to nomikai_path(@nomikai), notice: "This is your plan. Start swiping from your host screen."
  end

  def ensure_open
    existing = existing_participant
    return redirect_to resume_path(existing), status: :see_other if existing

    return if @nomikai.accepting_participants? && participant_capacity_available?

    unless @nomikai.accepting_participants?
      return render_unavailable("This event is no longer accepting new teammates.", status: :forbidden)
    end

    return render_unavailable("This plan is full. Ask the host for another plan.", status: :conflict)
  end

  # The host owns one group slot even before their participant record is created.
  # Called again inside the gathering lock before creating a new participant.
  def participant_capacity_available?
    @nomikai.current_participant_count < @nomikai.group_size.to_i
  end

  def render_unavailable(message, status:)
    @message = message
    render :unavailable, status: status
  end

  def existing_participant
    if current_user
      @nomikai.participants.find_by(user_id: current_user.id)
    else
      token = (session[:guest_participants] || {})[@nomikai.id.to_s]
      @nomikai.participants.find_by(token: token, user_id: nil) if token.present?
    end
  end

  def remember_guest(participant)
    entries = (session[:guest_participants] || {}).dup
    entries.delete(@nomikai.id.to_s)
    entries[@nomikai.id.to_s] = participant.token
    session[:guest_participants] = entries.to_a.last(10).to_h
  end

  # Called inside the gathering's row lock, so two guests get different names.
  def next_guest_name
    used = @nomikai.participants.pluck(:nickname).filter_map do |name|
      match = name.to_s.match(/\AGuest (\d+)\z/i)
      match[1].to_i if match
    end
    "Guest #{(used.max || 0) + 1}"
  end

  def resume_path(participant)
    if participant.completed_at.present? || !participant.nomikai.collecting_swipes?
      participant_path(participant.token)
    else
      participant_swipes_path(participant.token)
    end
  end

  # Use the typed name; fall back to "Guest N" if it is blank.
  def guest_nickname
    params[:nickname].to_s.squish.truncate(30, omission: "").presence || next_guest_name
  end
end
