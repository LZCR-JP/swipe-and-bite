require "test_helper"

class RestaurantRankerTest < ActiveSupport::TestCase
  setup do
    @places = [
      { "id" => "a" },
      { "id" => "b" },
      { "id" => "c" }
    ]
  end

  test "reorders candidates using AI ranking" do
    ranker = RestaurantRanker.new(
      {},
      requester: ->(_) { "[2,0,1]" }
    )

    assert_equal %w[c a b],
                 ranker.call(@places).map { |p| p["id"] }
  end

  test "rejects duplicate indexes" do
    ranker = RestaurantRanker.new(
      {},
      requester: ->(_) { "[0,0,2]" }
    )

    assert_equal @places, ranker.call(@places)
  end

  test "rejects unknown indexes" do
    ranker = RestaurantRanker.new(
      {},
      requester: ->(_) { "[0,1,99]" }
    )

    assert_equal @places, ranker.call(@places)
  end

  test "keeps original order when AI fails" do
    ranker = RestaurantRanker.new(
      {},
      requester: ->(_) { raise "API unavailable" }
    )

    assert_equal @places, ranker.call(@places)
  end
end
