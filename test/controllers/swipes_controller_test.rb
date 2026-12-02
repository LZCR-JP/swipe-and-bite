require "test_helper"

class SwipesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @nomikai = create_nomikai
    @participant = @nomikai.participants.create!(nickname: "Guest 1")
    @card = @nomikai.nomikai_vibe_cards.create!(position: 1, vibe_card: VibeCard.create!(title: "Dinner", description: "Dinner", active: true, image_url: "/icon.png"))
    @finish_path = finish_participant_swipes_path(@participant.token)
  end

  test "last swipe opens restrictions without marking participant complete" do
    post participant_swipes_path(@participant.token), params: { nomikai_vibe_card_id: @card.id, liked: true }
    assert_nil @participant.reload.completed_at
    follow_redirect!
    assert_response :success
    assert_match "Dietary restrictions", response.body
    assert_select ".quick-entry--finish svg[role='img'][aria-label='1 of 1 swiped, 1 liked']", count: 1
    assert_select ".quick-entry--finish .swipe-progress__check", count: 1
  end

  test "swipe screen includes the tutorial and a replay button" do
    get participant_swipes_path(@participant.token)
    assert_response :success
    assert_select "[data-controller~='swipe-tutorial']" do
      assert_select "dialog.swipe-tutorial[data-swipe-tutorial-target='dialog']"
      assert_select "button.swipe-help-button[data-action='swipe-tutorial#open']"
    end
  end

  test "cinema deck shows only strong vibe characteristics and the current card position" do
    @card.vibe_card.update!(vibe_scores: { "casual" => 95, "lively" => 85, "cozy" => 75, "modern" => 70, "luxury" => 20 })
    get participant_swipes_path(@participant.token)
    assert_response :success
    assert_select ".swipe-card__stage img", count: 1
    assert_select ".swipe-card__vibe", count: 3
    assert_select ".swipe-card__vibe", text: "Casual"
    assert_select ".swipe-card__vibe", text: "Lively"
    assert_select ".swipe-card__vibe", text: "Cozy"
    assert_select ".swipe-card__type, .swipe-card__cuisine, .swipe-page-header__eyebrow", count: 0
    assert_select ".swipe-progress__position", text: "1/1"
    assert_select ".swipe-progress svg[role='img'][aria-label='0 of 1 swiped, 0 liked']", count: 1
    assert_select ".swipe-progress__food", count: 0
  end

  test "swipe deck preloads the next unanswered card without submitting it" do
    second = @nomikai.nomikai_vibe_cards.create!(position: 2, vibe_card: VibeCard.create!(title: "Next card", description: "Next", active: true, image_url: "/icon.svg"))
    third = @nomikai.nomikai_vibe_cards.create!(position: 3, vibe_card: VibeCard.create!(title: "Third card", description: "Third", active: true))

    get participant_swipes_path(@participant.token)
    assert_response :success
    assert_select "[data-swipe-deck-key='#{participant_swipes_path(@participant.token)}']", count: 1
    assert_select "article[data-swipe-target='card'][data-swipe-card-id='#{@card.id}'] h2", text: "Dinner"
    assert_select "article.swipe-card--preview[aria-hidden='true'][inert][data-swipe-card-id='#{second.id}']" do
      assert_select "h2", text: "Next card"
      assert_select "img[src='/icon.svg'][loading='eager']"
    end
    assert_select "input[name='nomikai_vibe_card_id'][value='#{second.id}']", count: 0
    assert_empty @participant.swipes

    post participant_swipes_path(@participant.token), params: { nomikai_vibe_card_id: @card.id, liked: true }
    follow_redirect!
    assert_select "article[data-swipe-target='card'][data-swipe-card-id='#{second.id}'] h2", text: "Next card"
    assert_select "article.swipe-card--preview h2", text: "Third card"
    assert_equal [@card.id], @participant.swipes.pluck(:nomikai_vibe_card_id)

    @participant.swipes.create!(nomikai_vibe_card: third, liked: false)
    get participant_swipes_path(@participant.token)
    assert_select "article[data-swipe-target='card'] h2", text: "Next card"
    assert_select ".swipe-card--preview", count: 0
  end

  test "finish cannot bypass the swipes" do
    post @finish_path
    assert_nil @participant.reload.completed_at
    assert_redirected_to participant_swipes_path(@participant.token)
  end

  test "finish saves only supported restrictions and records completion" do
    @participant.swipes.create!(nomikai_vibe_card: @card, liked: true)
    post @finish_path, params: { participant: { restrictions: ["Halal", "Nut allergy", "Unknown"], non_drinker: "1" } }
    assert_redirected_to participant_path(@participant.token)
    @participant.reload
    assert_equal ["Halal", "Nut allergy"], @participant.restrictions
    assert @participant.non_drinker?
    assert @participant.completed_at.present?
    post @finish_path
    assert_equal ["Halal", "Nut allergy"], @participant.reload.restrictions
  end

  test "finish with no restrictions works" do
    @participant.swipes.create!(nomikai_vibe_card: @card, liked: false)
    post @finish_path
    assert_redirected_to participant_path(@participant.token)
    assert @participant.reload.completed_at.present?
    assert_empty @participant.restrictions
  end

  test "guest goes from last swipe through preferences to a saved completion state" do
    post participant_swipes_path(@participant.token), params: { nomikai_vibe_card_id: @card.id, liked: true }
    follow_redirect!
    assert_select "form[action='#{@finish_path}']"
    assert_select "#finish-dietary-title .finish-dietary__optional", text: "Optional"
    assert_select ".quick-entry--finish .quick-entry__sub", count: 0
    assert_select ".finish-dietary .finish-hint", count: 0
    assert_select ".finish-dietary__note label", text: "Anything else?"
    assert_select "input[type='submit'][value='Finish']"

    get participant_path(@participant.token)
    assert_select "#participant-pick-title", text: "Almost done."

    post @finish_path, params: { participant: { restrictions: ["Vegan"], non_drinker: "0" } }
    assert_redirected_to participant_path(@participant.token)
    follow_redirect!
    assert_select "#participant-pick-title", text: "Swipes complete"
    assert_select ".participant-pick-card--waiting .plan-wait-indicator", text: /In progress/
    assert_match "Vegan", response.body

    get participant_swipes_path(@participant.token)
    assert_redirected_to participant_path(@participant.token)
  end

  test "swipe pages are exempt from the Turbo cache so back never shows a stale card or form" do
    get participant_swipes_path(@participant.token)
    assert_select "meta[name='turbo-cache-control'][content='no-cache']", count: 1

    @participant.swipes.create!(nomikai_vibe_card: @card, liked: true)
    get participant_swipes_path(@participant.token)
    assert_select "meta[name='turbo-cache-control'][content='no-cache']", count: 1
  end

  test "repeat finish keeps the first answers and tells the guest" do
    @participant.swipes.create!(nomikai_vibe_card: @card, liked: true)
    post @finish_path, params: { participant: { restrictions: ["Halal"] } }
    completed_at = @participant.reload.completed_at

    post @finish_path, params: { participant: { restrictions: ["Vegan"], non_drinker: "1" } }
    assert_redirected_to participant_path(@participant.token)
    assert_equal "Your preferences were already saved.", flash[:notice]
    @participant.reload
    assert_equal ["Halal"], @participant.restrictions
    assert_not @participant.non_drinker?
    assert_equal completed_at, @participant.completed_at
  end

  test "repeat finish after the plan closes still reports the saved answers, not a loss" do
    @participant.swipes.create!(nomikai_vibe_card: @card, liked: true)
    post @finish_path, params: { participant: { restrictions: ["Halal"] } }
    @nomikai.update!(status: "closed")

    post @finish_path, params: { participant: { restrictions: ["Vegan"] } }
    assert_redirected_to participant_path(@participant.token)
    assert_equal "Your preferences were already saved.", flash[:notice]
    assert_equal ["Halal"], @participant.reload.restrictions
  end

  test "finish on a closed plan does not save and tells the guest why" do
    @participant.swipes.create!(nomikai_vibe_card: @card, liked: true)
    @nomikai.update!(status: "closed")

    post @finish_path, params: { participant: { restrictions: ["Vegan"] } }
    assert_redirected_to participant_path(@participant.token)
    assert_equal SwipesController::CLOSED_MESSAGE, flash[:alert]
    assert_nil @participant.reload.completed_at
    assert_empty @participant.restrictions

    follow_redirect!
    assert_select "#participant-pick-title", text: "This plan has ended."
    assert_select ".flash-toast--alert", text: SwipesController::CLOSED_MESSAGE
  end

  test "finish after matches are found does not save and tells the guest why" do
    @participant.swipes.create!(nomikai_vibe_card: @card, liked: true)
    @nomikai.update!(matches_found_at: Time.current)

    post @finish_path, params: { participant: { restrictions: ["Vegan"] } }
    assert_redirected_to participant_path(@participant.token)
    assert_equal SwipesController::CLOSED_MESSAGE, flash[:alert]
    assert_nil @participant.reload.completed_at
  end

  test "swiping on a closed plan tells the guest the answer was not saved" do
    @nomikai.update!(status: "closed")

    post participant_swipes_path(@participant.token), params: { nomikai_vibe_card_id: @card.id, liked: true }
    assert_redirected_to participant_path(@participant.token)
    assert_equal SwipesController::CLOSED_MESSAGE, flash[:alert]
    assert_empty @participant.swipes.reload
  end

  test "opening swipes on a closed plan redirects without an alert" do
    @nomikai.update!(status: "closed")

    get participant_swipes_path(@participant.token)
    assert_redirected_to participant_path(@participant.token)
    assert_nil flash[:alert]
  end
end
