require "test_helper"

class SwipesHelperTest < ActionView::TestCase
  test "empty plate draws no ring and no food" do
    plate = plate_progress(done: 0, liked: 0, total: 10)
    assert_equal "0.0 100.53", plate[:dasharray]
    assert_nil plate[:food_radius]
    assert_not plate[:done]
    assert_equal "0 of 10 swiped, 0 liked", plate[:label]
  end

  test "ring counts all swipes and food grows with likes only" do
    plate = plate_progress(done: 3, liked: 2, total: 10)
    assert_equal "30.16 100.53", plate[:dasharray]
    assert_in_delta 4.47, plate[:food_radius], 0.01
    assert_not plate[:done]
    assert_equal "3 of 10 swiped, 2 liked", plate[:label]
  end

  test "finished deck has a full ring and is done" do
    plate = plate_progress(done: 10, liked: 0, total: 10)
    assert_equal "100.53 100.53", plate[:dasharray]
    assert plate[:done]
  end
end
