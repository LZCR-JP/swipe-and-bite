# Public "enter your code" screen for teammates joining without a link.
class JoinCodesController < ApplicationController
  rate_limit to: 10, within: 1.minute, only: :create,
             with: -> { redirect_to join_code_path, alert: "Too many attempts. Please wait a minute and try again." }

  # Codes are only 4 digits, so the preview gets its own limit to make guessing impractical.
  rate_limit to: 20, within: 1.minute, only: :preview, name: "join-preview",
             with: -> { render json: { error: "rate_limited", message: "Too many attempts. Please wait a minute and try again." }, status: :too_many_requests }

  def new
    @code = params[:code]
  end

  def create
    @code = (params[:code] || params.dig(:join, :code)).to_s.strip
    nomikai = Nomikai.find_by_join_code(@code)

    @error =
      if @code.blank?
        "Enter the code your host shared with you."
      elsif nomikai.nil?
        "We couldn't find an event with that code. Double-check it with your host. It may have been replaced."
      elsif current_user && nomikai.user_id == current_user.id
        return redirect_to nomikai_path(nomikai), notice: "This is your plan. Start swiping from your host screen."
      elsif !nomikai.accepting_participants?
        "This event is no longer accepting new teammates."
      end

    return redirect_to join_with_code_path(nomikai.formatted_join_code) if @error.nil?

    render :new, status: :unprocessable_entity
  end

  # GET /join/preview?code=4729 — a small, non-sensitive summary shown before joining.
  # Only these fields leave the server: no tokens, ids, emails, budget or participant names.
  def preview
    response.headers["Cache-Control"] = "no-store"
    nomikai = Nomikai.find_by_join_code(params[:code].to_s.strip)

    return render(json: { error: "not_found" }, status: :not_found) if nomikai.nil?

    own_plan = current_user && nomikai.user_id == current_user.id
    unless own_plan || nomikai.accepting_participants?
      return render json: { error: "closed", message: "This plan is no longer accepting new teammates." }, status: :gone
    end

    render json: {
      meal: nomikai.meal_period,
      location: nomikai.area == "Selected on map" ? "Meeting point" : nomikai.area,
      starts_at: preview_starts_at(nomikai),
      when_label: preview_when_label(nomikai),
      host_name: nomikai.user.name.to_s.strip.presence, # never the email-based fallback
      people: nomikai.group_size
    }
  end

  private

  def preview_starts_at(nomikai)
    date = nomikai.scheduled_date
    return unless date

    hour, minute = nomikai.start_time.to_s.split(":").map(&:to_i)
    return date.iso8601 unless nomikai.start_time.to_s.match?(/\A\d{1,2}:\d{2}\z/)

    Time.find_zone!("Tokyo").local(date.year, date.month, date.day, hour, minute).iso8601
  end

  def preview_when_label(nomikai)
    date = nomikai.scheduled_date
    return unless date

    today = Nomikai.today_in_japan
    day = if date == today then "Today"
          elsif date == today + 1 then "Tomorrow"
          else date.strftime("%a, %b %-d")
          end
    [day, nomikai.start_time.presence].compact.join(" ")
  end
end
