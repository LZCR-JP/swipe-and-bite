class Participant < ApplicationRecord
  belongs_to :nomikai
  belongs_to :invitation, optional: true
  belongs_to :user, optional: true

  DIETARY_GROUPS = {
    "Dietary preferences" => ["Vegetarian", "Vegan", "Pescatarian", "No raw food", "No spicy food"],
    "Religious and cultural requirements" => ["Halal", "Kosher", "No pork", "No beef"],
    "Intolerances" => ["Gluten-free", "Dairy-free", "Lactose-free"],
    "Allergies" => ["Seafood allergy", "Fish allergy", "Shellfish allergy", "Crab allergy", "Shrimp allergy", "Nut allergy", "Peanut allergy", "Tree nut allergy", "Egg allergy", "Milk allergy", "Wheat allergy", "Soy allergy", "Sesame allergy", "Buckwheat allergy"]
  }.freeze
  DIETARY_RESTRICTIONS = DIETARY_GROUPS.values.flatten.freeze
  ATTENDANCE_STATES = %w[pending attending declined].freeze
  validates :attendance, inclusion: { in: ATTENDANCE_STATES }, allow_nil: true
  scope :attending, -> { where(attendance: "attending") }
  scope :declined, -> { where(attendance: "declined") }
  has_many :swipes, dependent: :destroy
  has_many :candidate_votes, dependent: :destroy

  has_secure_token :token

  validates :nickname, presence: true, length: { maximum: 30 }
  validates :budget_max, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :non_drinker, inclusion: { in: [true, false] }

  after_create :accept_invitation, if: :invitation
  # Joining, finishing swipes and RSVPs change what the host sees, not what other guests see.
  # Skipped when the whole plan is being deleted.
  after_commit -> { nomikai.broadcast_live_update(guests: false) unless nomikai.nil? || nomikai.destroyed? }

  def host?
    user_id.present? && user_id == nomikai.user_id
  end

  private

  def accept_invitation
    invitation.accept!
  end
end
