require "test_helper"

class ParticipantBadgeTest < ActiveSupport::TestCase
  test "every slot in a plan gets a distinct food and theme pair" do
    [1, 42, 9_999].each do |nomikai_id|
      pairs = (0...ParticipantBadge::COMBOS).map do |slot|
        badge = ParticipantBadge.for_slot(nomikai_id, slot)
        [badge.food, badge.theme]
      end
      assert_equal ParticipantBadge::COMBOS, pairs.uniq.size
    end
  end

  test "there are at least 96 combinations from 12+ foods and 8 themes" do
    assert_operator ParticipantBadge::FOODS.size, :>=, 12
    assert_equal 8, ParticipantBadge::THEMES.size
    assert_operator ParticipantBadge::COMBOS, :>=, 96
  end

  test "the same slot in the same plan always gives the same badge" do
    a = ParticipantBadge.for_slot(7, 3)
    b = ParticipantBadge.for_slot(7, 3)
    assert_equal [a.food, a.theme], [b.food, b.theme]
  end

  test "host is slot 0 and guests follow join order, distinct for a full 50-person plan" do
    nomikai = create_nomikai(group_size: 50)
    nomikai.participants.create!(nickname: "Host", user: nomikai.user)
    guests = 49.times.map { |i| nomikai.participants.create!(nickname: "Guest #{i}") }

    slots = ParticipantBadge.slots_for(nomikai)
    host = nomikai.participants.find_by(user: nomikai.user)
    assert_equal 0, slots[host.id]
    assert_equal (1..49).to_a, guests.map { |guest| slots[guest.id] }

    badges = slots.values.map { |slot| b = ParticipantBadge.for_slot(nomikai.id, slot); [b.food, b.theme] }
    assert_equal 50, badges.uniq.size
  end
end
