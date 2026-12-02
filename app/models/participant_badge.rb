require "zlib"

# A luxury enamel-pin avatar: one food emblem on one metal-rim + enamel theme.
#
# Assignment is per plan (Nomikai) and collision-free:
#   * the host is always slot 0, guests take slots 1..n in join order (participant id);
#     participants are never deleted one by one, so a person's slot never changes.
#   * slot k maps to combo (offset + k * STRIDE) mod COMBOS. STRIDE is coprime with COMBOS,
#     so slots 0..COMBOS-1 hit every combo exactly once: no duplicates for up to 112 people
#     (plans are capped at 50). The offset is seeded by the plan id so plans look different.
class ParticipantBadge
  FOODS = %w[pizza croissant sushi ramen espresso wine burger taco avocado dumpling cupcake cutlery onigiri donut].freeze

  THEMES = %w[
    gold-emerald rosegold-obsidian platinum-sapphire bronze-ivory
    copper-slate gunmetal-saffron gold-ruby silver-terracotta
  ].freeze

  COMBOS = FOODS.size * THEMES.size # 112
  STRIDE = 41 # coprime with 112

  HOST_SLOT = 0

  attr_reader :food, :theme, :slot

  def self.for_slot(nomikai_id, slot)
    offset = Zlib.crc32("swipe-and-bite:nomikai:#{nomikai_id}") % COMBOS
    new((offset + slot.to_i * STRIDE) % COMBOS, slot)
  end

  # { participant_id => slot } for one plan, from a single query.
  def self.slots_for(nomikai)
    guest_slot = 0
    nomikai.participants.order(:id).pluck(:id, :user_id).to_h do |id, user_id|
      if user_id.present? && user_id == nomikai.user_id
        [id, HOST_SLOT]
      else
        [id, guest_slot += 1]
      end
    end
  end

  def initialize(combo, slot)
    @food = FOODS[combo % FOODS.size]
    @theme = THEMES[combo / FOODS.size]
    @slot = slot
  end

  def food_label
    food == "cutlery" ? "steak knife and fork" : food
  end

  def theme_label
    theme.sub("rosegold", "rose gold").tr("-", " ")
  end
end
