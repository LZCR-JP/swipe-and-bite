module SwipesHelper
  PLATE_RING_RADIUS = 16
  # Ring inner edge is 14.5; a max of 10 keeps a visible white gap around the food.
  PLATE_FOOD_MAX_RADIUS = 10
  PLATE_CIRCUMFERENCE = 2 * Math::PI * PLATE_RING_RADIUS

  # Geometry for the plate progress SVG (40x40 viewBox).
  # The ring counts every answered card; the food circle's area grows with likes only.
  def plate_progress(done:, liked:, total:)
    total = [total.to_i, 0].max
    done = done.to_i.clamp(0, total)
    liked = liked.to_i.clamp(0, done)
    filled = total.positive? ? PLATE_CIRCUMFERENCE * done / total : 0.0

    {
      dasharray: "#{filled.round(2)} #{PLATE_CIRCUMFERENCE.round(2)}",
      food_radius: liked.positive? ? (PLATE_FOOD_MAX_RADIUS * Math.sqrt(liked.fdiv(total))).round(2) : nil,
      done: total.positive? && done == total,
      label: "#{done} of #{total} swiped, #{liked} liked"
    }
  end
end
