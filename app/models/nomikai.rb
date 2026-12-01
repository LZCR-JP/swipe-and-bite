require "digest"

class Nomikai < ApplicationRecord
  STATUSES = ["open", "closed"].freeze

  ACTIVE_DECISIONS = %w[pending voting rejected].freeze
  scope :ongoing, -> { where(status: "open", decision_state: ACTIVE_DECISIONS) }
  scope :finished, -> { where(decision_state: %w[confirmed legacy]) }
  validates :decision_state, inclusion: { in: ACTIVE_DECISIONS + %w[confirmed legacy] }

  def ongoing?
    status == "open" && ACTIVE_DECISIONS.include?(decision_state)
  end

  def matches_ready?
    matches_found_at.present?
  end

  def collecting_swipes?
    ongoing? && !matches_ready?
  end

  def finished?
    %w[confirmed legacy].include?(decision_state)
  end

  def confirmed?
    decision_state == "confirmed"
  end

  def restaurant_feedback_open?
    ongoing? && decision_state == "voting" && candidates.where(selected: true).exists?
  end

  def voting_participants
    participants.where(user_id: nil).or(participants.where.not(user_id: user_id))
  end

  def host_name
    user.name.presence || user.email.split("@").first
  end

  def all_votes_received?
    selected = candidates.find_by(selected: true)
    eligible = voting_participants
    selected.present? && eligible.exists? &&
      selected.candidate_votes.where(participant_id: eligible.select(:id)).count == eligible.count
  end

  def attendance_summary
    guests = voting_participants
    attending = guests.where(attendance: "attending").count
    declined = guests.where(attendance: "declined").count
    pending = guests.where(attendance: "pending").count
    # The host always attends, so they count as one confirmed person.
    { attending: attending + 1, declined: declined, pending: pending, total: guests.count + 1 }
  end

  def confirm_restaurant!
    transaction do
      update!(decision_state: "confirmed", confirmed_at: Time.current, status: "closed")
      voting_participants.update_all(attendance: "pending")
    end
  end

  def decision_signature(include_time_votes: false)
    selected = candidates.find_by(selected: true)
    votes = selected ? selected.candidate_votes.where(participant_id: voting_participants.select(:id)) : CandidateVote.none
    rsvps = voting_participants.where(attendance: %w[attending declined])
    signature = [status, decision_state, decision_round, matches_found_at&.to_i, selected&.id, votes.count,
     votes.where(approved: true).count, rsvps.where(attendance: "attending").count, rsvps.where(attendance: "declined").count].join(":")
    schedule = schedule_signature(include_time_votes: include_time_votes)
    schedule ? "#{signature}:#{schedule}" : signature
  end

  JOIN_CODE_PREFIX = "SWIPE".freeze
  JOIN_CODE_LENGTH = 4

  belongs_to :user
  has_many :participants, dependent: :destroy
  has_many :invitations, dependent: :destroy
  has_many :candidates, dependent: :destroy
  has_many :nomikai_vibe_cards, dependent: :destroy
  has_many :vibe_cards, through: :nomikai_vibe_cards
  has_many :venues, through: :candidates

  has_secure_token :share_token

  # Live updates over Action Cable (Solid Cable). Pages subscribe with `turbo_stream_from`:
  #   [plan, :host]          the host's plan page and Plans card; refreshes (morphs) in place
  #   [plan, :guests]        each guest's plan dashboard; refreshes in place
  #   [plan, :notifications] the layout's toast/celebration listener (custom `plan_update` action),
  #                          so pages like the swipe deck are never reloaded by another plan's change
  after_update_commit :broadcast_live_update

  before_validation :set_default_name, on: :create
  before_validation :assign_join_code, on: :create

  validates :area, presence: true
  validates :meal_period, inclusion: { in: %w[lunch dinner] }
  validate :coordinates_for_map_location

  def coordinates_for_map_location
    errors.add(:area, "requires a meeting point") if area == "Selected on map" && (latitude.nil? || longitude.nil?)
    return unless latitude.nil? != longitude.nil?

    errors.add(:area, "requires both coordinates")
  end
  validates :group_size, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 50 }
  validate :group_size_cannot_be_less_than_current_participant_count, if: :group_size_changed?
  validates :budget_per_person, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :latitude, numericality: { greater_than_or_equal_to: -90, less_than_or_equal_to: 90 }, allow_nil: true
  validates :longitude, numericality: { greater_than_or_equal_to: -180, less_than_or_equal_to: 180 }, allow_nil: true
  validates :status, inclusion: { in: STATUSES }
  validates :join_code, presence: true, uniqueness: true

  def self.normalize_join_code(input)
    input.to_s.upcase.gsub(/[\s-]/, "").delete_prefix(JOIN_CODE_PREFIX)
  end

  def self.find_by_join_code(input)
    code = normalize_join_code(input)
    numeric = code.match?(/\A[0-9]{4}\z/)
    legacy = code.match?(/\A[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}\z/)
    return unless numeric || legacy

    find_by(join_code: code)
  end

  def self.generate_join_code
    used = where("join_code ~ ?", "^[0-9]{4}$").pluck(:join_code)
    available = (0...10_000).map { |number| format("%04d", number) } - used
    raise "No join codes available" if available.empty?

    available.fetch(SecureRandom.random_number(available.length))
  end

  def formatted_join_code
    join_code.match?(/\A[0-9]{4}\z/) ? join_code : "#{JOIN_CODE_PREFIX}-#{join_code}"
  end

  # Revokes the current code; anyone holding the old one can no longer join.
  def regenerate_join_code!
    update!(join_code: self.class.generate_join_code)
  end

  # Use the calendar date in Japan, without changing the application's time zone.
  def self.today_in_japan
    Time.current.in_time_zone("Tokyo").to_date
  end

  def self.time_slots_for(meal)
    hours = meal == "lunch" ? (11..15) : (17..22)
    hours.flat_map { |hour| [format("%02d:00", hour), format("%02d:30", hour)] }[0...-1]
  end

  def time_slots
    self.class.time_slots_for(meal_period)
  end

  def scheduled_date
    event_date&.in_time_zone("Tokyo")&.to_date
  end

  def scheduled_date=(value)
    date = Date.iso8601(value.to_s)
    self.event_date = Time.find_zone!("Tokyo").local(date.year, date.month, date.day)
  rescue ArgumentError
    self.event_date = nil
  end

  def schedule_label
    return unless scheduled_date

    time_label = start_time.presence || ("Time TBD" if time_mode == "vote")
    time_label = "#{time_label} (proposed)" if time_mode == "vote" && start_time.present? && !confirmed?
    [scheduled_date.strftime("%a, %b %-d, %Y"), time_label].compact.join(" · ")
  end

  def time_voting_open?
    time_mode == "vote" && collecting_swipes?
  end

  def time_vote_counts
    ballots = voting_participants.where.not(time_vote_submitted_at: nil).pluck(:available_times)
    time_slots.index_with { |slot| ballots.count { |ballot| Array(ballot).include?(slot) } }
  end

  def schedule_signature(include_time_votes: false)
    return if time_mode.blank?

    parts = [scheduled_date, time_mode, start_time]
    if include_time_votes && time_mode == "vote" && ongoing?
      parts << Digest::SHA256.hexdigest(voting_participants.order(:id).pluck(:id, :available_times, :time_vote_submitted_at).to_json)
    end
    parts.join("|")
  end

  def accepting_participants?
    return false unless collecting_swipes?
    return event_date.nil? || event_date.future? if time_mode.blank? # legacy plans

    scheduled_date.present? && scheduled_date >= self.class.today_in_japan
  end

  validate :validate_schedule

  def validate_schedule
    return if time_mode.blank? && !will_save_change_to_time_mode?

    if persisted? && collecting_swipes? && (will_save_change_to_event_date? || will_save_change_to_meal_period? || will_save_change_to_time_mode?) &&
       participants.where.not(time_vote_submitted_at: nil).exists?
      errors.add(:event_date, "and meal/time mode cannot change after availability has been submitted")
    end
    errors.add(:time_mode, "is invalid") unless %w[fixed vote].include?(time_mode)
    errors.add(:event_date, "is required") if scheduled_date.nil?
    if scheduled_date && (new_record? || will_save_change_to_event_date?) && scheduled_date < self.class.today_in_japan
      errors.add(:event_date, "cannot be in the past")
    end
    if time_mode == "fixed" || start_time.present?
      errors.add(:start_time, "must match the meal period") unless time_slots.include?(start_time)
    end
  end

  # Cheap: each broadcast is a small signal, and every page re-renders itself for its own viewer.
  # Guest changes (joins, finished swipes, RSVPs) only matter to the host, so pass guests: false.
  def broadcast_live_update(guests: true)
    Turbo::StreamsChannel.broadcast_refresh_to(self, :host)
    return unless guests

    Turbo::StreamsChannel.broadcast_refresh_to(self, :guests)
    Turbo::StreamsChannel.broadcast_action_to(self, :notifications, action: :plan_update)
  end

  # Polling safety net (live-refresh controller, every 15 s) compares this with the value
  # rendered in the page. The host's value also tracks the lobby: joined, finished, group size.
  def live_signature(audience)
    return decision_signature unless audience == :host

    [decision_signature(include_time_votes: true), participants.count,
     participants.where.not(completed_at: nil).count, group_size].join(":")
  end

  def current_participant_count
    participants.count + (participants.exists?(user_id: user_id) ? 0 : 1)
  end

  private

  def set_default_name
    return unless name.blank?

    self.name = "#{meal_period.to_s.capitalize} gathering"
  end

  def assign_join_code
    self.join_code ||= self.class.generate_join_code
  end

  def group_size_cannot_be_less_than_current_participant_count
    return unless persisted? && collecting_swipes?
    return if group_size.nil?
    return if group_size.to_i >= current_participant_count

    errors.add(:group_size, "cannot be smaller than the number of people already in the plan")
  end
end
