require "test_helper"

class DietaryRestrictionsTest < ActionDispatch::IntegrationTest
  test "expanded selections and optional notes use the existing AI restrictions field" do
    plan = create_nomikai
    participant = plan.participants.create!(nickname: "Guest")
    card = plan.nomikai_vibe_cards.create!(position: 1, vibe_card: VibeCard.create!(title: "Dinner", description: "Dinner", active: true, image_url: "/icon.png"))
    participant.swipes.create!(nomikai_vibe_card: card, liked: true)
    get participant_swipes_path(participant.token)
    assert_response :success
    assert_select 'input[name="participant[restrictions][]"][value="Pescatarian"]'
    assert_select 'input[name="participant[restrictions][]"][value="Shellfish allergy"]'
    assert_select 'textarea[name="participant[other_restrictions]"]'
    assert_select "details.finish-dietary__more", count: 1 do
      assert_select 'input[name="participant[restrictions][]"][value="Pescatarian"]', count: 1
    end
    Participant::DIETARY_RESTRICTIONS.each do |restriction|
      assert_select 'input[name="participant[restrictions][]"][value=?]', restriction, count: 1
    end
    post finish_participant_swipes_path(participant.token), params: { participant: {
      restrictions: ["Halal", "Shellfish allergy", "Unknown"], other_restrictions: "  No raw fish  ", non_drinker: "1" } }
    assert_equal ["Halal", "Shellfish allergy", "Other: No raw fish"], participant.reload.restrictions
    assert participant.non_drinker?
    assert participant.completed_at.present?
    assert_equal 1, NomikaiPreferenceSummary.new(plan).call[:dietary_restrictions]["Other: No raw fish"]
  end
end
