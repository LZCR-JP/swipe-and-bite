class VibeCardSelector
  CARD_LIMIT = 10
  FOOD_TARGET = 5
  ATMOSPHERE_TARGET = 5

  def initialize(nomikai)
    @nomikai = nomikai
    @fallback_used = false
  end

  def call
    @nomikai.with_lock do
      build_deck unless @nomikai.nomikai_vibe_cards.exists?
      @nomikai.nomikai_vibe_cards
    end
  end

  def fallback?
    return true if @fallback_used

    @nomikai.nomikai_vibe_cards.includes(:vibe_card).any? do |nomikai_vibe_card|
      !matches_event_limits?(nomikai_vibe_card.vibe_card)
    end
  end

  private

  def build_deck
    cards = matching_cards
    cards = fallback_cards if cards.empty?

    cards.each_with_index do |card, index|
      @nomikai.nomikai_vibe_cards.create!(vibe_card: card, position: index + 1)
    end
  end

  def fallback_cards
    @fallback_used = true
    balanced_cards(photo_cards)
  end

  def photo_cards
    VibeCard.where(active: true)
            .where.not(image_url: [nil, ""])
  end

  def matching_cards
    balanced_cards(filter_by_budget(filter_by_group_size(photo_cards)))
  end

  def filter_by_group_size(scope)
    size = @nomikai.group_size

    scope.where("min_group_size IS NULL OR min_group_size <= ?", size)
         .where("max_group_size IS NULL OR max_group_size >= ?", size)
  end

  def filter_by_budget(scope)
    budget = @nomikai.budget_per_person
    return scope if budget.nil?

    scope.where("min_budget IS NULL OR min_budget <= ?", budget)
         .where("max_budget IS NULL OR max_budget >= ?", budget)
  end

  # Keep one shared deck per plan; only newly generated decks use this limit.
  def balanced_cards(scope)
    pool = scope.to_a.shuffle
    food, other = pool.partition { |card| card.image_type == "food" }
    atmosphere = other.select { |card| %w[venue people].include?(card.image_type) }

    chosen = diverse_cards(food, FOOD_TARGET) { |card| cuisine_key(card) }
    chosen += diverse_atmosphere_cards(atmosphere, ATMOSPHERE_TARGET)

    # Never expand outside the budget/group filter just to reach ten cards.
    # If either type is scarce, use other eligible photos without duplicates.
    remaining = pool - chosen
    chosen.concat(remaining.take(CARD_LIMIT - chosen.size))
    chosen.shuffle
  end

  def diverse_cards(cards, limit)
    groups = cards.group_by { |card| yield(card) }
    chosen = groups.values.map(&:first).take(limit)
    chosen + (cards - chosen).take(limit - chosen.size)
  end

  def diverse_atmosphere_cards(cards, limit)
    return [] if cards.empty? || limit <= 0

    people = cards.select { |card| card.image_type == "people" }
    chosen = [people.sample || cards.sample]

    while chosen.size < limit - 1
      remaining = cards - chosen
      break if remaining.empty?

      distances = remaining.map do |candidate|
        chosen.map do |selected|
          vibe_distance(candidate, selected)
        end.min
      end

      max_distance = [distances.max.to_f, 1.0].max

      weights = distances.map do |distance|
        1.0 + 3.0 * (distance / max_distance)**2
      end

      threshold = rand * weights.sum

      selected = remaining.zip(weights).find do |_, weight|
        threshold -= weight
        threshold < 0
      end

      chosen << (selected&.first || remaining.last)
    end

    remaining = cards - chosen

    if chosen.size < limit && remaining.any?
      chosen << remaining.sample
    end

    chosen
  end

  def vibe_distance(first, second)
    a = first.vibe_scores || {}
    b = second.vibe_scores || {}

    keys = (a.keys | b.keys)

    keys.sum do |key|
      (a[key].to_f - b[key].to_f).abs
    end
  end

  def cuisine_key(card)
    card.cuisine.to_s.strip.downcase
  end

  def vibe_key(card)
    scores = (card.vibe_scores || {}).select { |_, score| score.is_a?(Numeric) }
    scores.max_by { |_, score| score }&.first || "unspecified"
  end

  def matches_event_limits?(card)
    within_range?(card.min_budget, card.max_budget, @nomikai.budget_per_person) &&
      within_range?(card.min_group_size, card.max_group_size, @nomikai.group_size)
  end

  def within_range?(min, max, value)
    return true if value.nil?

    (min.nil? || min <= value) && (max.nil? || max >= value)
  end
end
