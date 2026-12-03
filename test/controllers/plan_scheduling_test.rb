require "test_helper"

class PlanSchedulingTest < ActionDispatch::IntegrationTest
  setup do
    @host = create_host
  end

  test "new plan defaults to today's date in Japan" do
    sign_in @host
    get new_nomikai_path
    assert_response :success
    assert_select 'input[name="nomikai[scheduled_date]"][value=?]', Nomikai.today_in_japan.to_s
    assert_select 'input[type="range"][name="nomikai[budget_per_person]"][min="500"][max="20000"][step="500"][value="3000"]', count: 1
    assert_select 'output[data-budget-input-target="amount"]', text: "¥3,000"
    assert_select 'input[name="nomikai[time_mode]"][value="fixed"][checked]'
    assert_select 'select[name="nomikai[start_time]"] option[value="19:00"][selected]'
    assert_select 'div.meeting-create__time-mode[role="group"] input[type="radio"]', count: 2
    assert_select 'div.meeting-create__time-mode[role="group"] .sb-emoji[aria-hidden="true"]', count: 2
    assert_select 'input.meeting-create__budget-slider[style*="--budget-progress:"]'
    assert_select '[data-plan-schedule-target="fixed"] select[required]:not([disabled])'
    assert_select '[data-plan-schedule-target="vote"][hidden]'
  end

  test "same-day lunch is saved and guests can see the date and time before joining" do
    sign_in @host
    assert_difference "Nomikai.count", 1 do
      post nomikais_path, params: { nomikai: { area: "Shibuya", group_size: 4,
        budget_per_person: 4000, meal_period: "lunch", scheduled_date: Nomikai.today_in_japan.to_s,
        time_mode: "fixed", start_time: "12:30" } }
    end
    plan = @host.nomikais.last
    assert_equal Nomikai.today_in_japan, plan.scheduled_date
    assert_equal "12:30", plan.start_time
    assert_equal 4000, plan.budget_per_person
    assert plan.accepting_participants?
    sign_out @host
    get join_path(plan.share_token)
    assert_response :success
    assert_match "12:30", response.body
    assert_includes response.body, plan.scheduled_date.strftime("%a, %b %-d, %Y")
    assert_no_match "Time TBD", response.body
  end

  test "editing preserves a legacy budget outside the default slider range" do
    sign_in @host
    plan = create_nomikai(user: @host, budget_per_person: 25375,
      scheduled_date: Nomikai.today_in_japan, time_mode: "fixed", start_time: "19:00")
    get edit_nomikai_path(plan)
    assert_response :success
    assert_select 'input[type="range"][name="nomikai[budget_per_person]"][max="25375"][step="1"][value="25375"]'
    assert_select 'output[data-budget-input-target="amount"]', text: "¥25,375"
  end

  test "editing a time vote plan keeps the vote mode and disables fixed time" do
    sign_in @host
    plan = create_nomikai(user: @host, scheduled_date: Nomikai.today_in_japan,
      time_mode: "vote", meal_period: "lunch")
    get edit_nomikai_path(plan)
    assert_response :success
    assert_select 'input[name="nomikai[time_mode]"][value="vote"][checked]'
    assert_select '[data-plan-schedule-target="fixed"][hidden] select[disabled]:not([required])'
    assert_select '[data-plan-schedule-target="vote"]:not([hidden])', text: "Guests vote on a time."
  end

  test "meal period and date are validated on the server" do
    plan = @host.nomikais.build(area: "Ginza", group_size: 4, meal_period: "lunch",
      scheduled_date: Nomikai.today_in_japan, time_mode: "fixed", start_time: "19:00")
    assert_not plan.valid?
    assert plan.errors[:start_time].present?
    plan.start_time = "12:00"
    plan.scheduled_date = Nomikai.today_in_japan - 1
    assert_not plan.valid?
    assert plan.errors[:event_date].present?
  end

  test "availability is collected with dietary preferences before restaurant voting" do
    plan = create_nomikai(user: @host, time_mode: "vote", scheduled_date: Nomikai.today_in_japan,
      meal_period: "dinner")
    guest = plan.participants.create!(nickname: "Guest 1")
    other = plan.participants.create!(nickname: "Guest 2")
    card = plan.nomikai_vibe_cards.create!(position: 1, vibe_card: VibeCard.create!(title: "Dinner", description: "Dinner", active: true, image_url: "/icon.png"))
    [guest, other].each { |person| person.swipes.create!(nomikai_vibe_card: card, liked: true) }
    get participant_swipes_path(guest.token)
    assert_response :success
    assert_select 'input[name="participant[available_times][]"][value="19:00"]'
    assert_select 'input[name="participant[available_times][]"][value="12:00"]', count: 0
    assert_select 'textarea[name="participant[other_restrictions]"]'
    post finish_participant_swipes_path(guest.token), params: { participant: { available_times: ["12:00"] } }
    assert_response :unprocessable_entity
    assert_nil guest.reload.completed_at
    post finish_participant_swipes_path(guest.token), params: { participant: { available_times: ["", "18:30", "19:00", "19:00"], restrictions: ["Halal"] } }
    assert_redirected_to participant_path(guest.token)
    assert_equal ["18:30", "19:00"], guest.reload.available_times
    assert_equal ["Halal"], guest.restrictions
    assert guest.time_vote_submitted_at.present?
    post finish_participant_swipes_path(other.token), params: { participant: { available_times: ["", "19:00", "20:00"] } }
    assert_equal 2, plan.time_vote_counts["19:00"]
    plan.update!(matches_found_at: Time.current)
    candidate = plan.candidates.create!(venue: Venue.create!(google_place_id: "combined-vote-test", name: "Test Restaurant", primary_type: "Izakaya"))
    sign_in @host
    get nomikai_path(plan)
    assert_response :success
    assert_select 'section[aria-label="Time voting results"]', count: 0
    get candidate_decision_nomikai_path(plan, candidate_id: candidate.id)
    assert_response :success
    assert_select 'section[aria-label="Time voting results"]' do
      assert_select 'input[name="start_time"][value="19:00"]'
      assert_select '.plan-time-picker__option--top', count: 1 do
        assert_select 'input[name="start_time"][value="19:00"]'
        assert_select '.plan-time-picker__count', text: "2/2 available"
      end
      assert_select 'progress', count: 0
      assert_select 'input[type="submit"][value="Start voting"]'
    end
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "vote", start_time: "12:00" }
    assert_not plan.reload.restaurant_feedback_open?
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "vote", start_time: "19:00" }
    assert plan.reload.restaurant_feedback_open?
    assert_equal "19:00", plan.start_time
    sign_out @host
    get participant_path(guest.token)
    assert_response :success
    assert_includes response.body, "19:00 (proposed)"
    assert_select 'input[name="available_times[]"]', count: 0
    assert_select 'input[name="participant[available_times][]"]', count: 0
    vote = { candidate_id: candidate.id, decision_round: plan.decision_round, approved: true }
    post participant_candidate_votes_path(guest.token), params: vote
    assert_equal 1, guest.candidate_votes.count
    sign_in @host
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "confirm" }
    assert_not plan.reload.confirmed?
    sign_out @host
    post participant_candidate_votes_path(other.token), params: vote.merge(approved: false)
    assert_equal "voting", plan.reload.decision_state
    assert_equal 2, plan.time_vote_counts["19:00"]
    assert plan.all_votes_received?
    sign_in @host
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "confirm", start_time: "20:00" }
    assert_not plan.reload.confirmed?
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "confirm" }
    assert plan.reload.confirmed?
    assert_equal "19:00", plan.start_time
    assert_nil guest.reload.attendance
    sign_out @host
    get participant_path(guest.token)
    assert_response :success
    assert_select ".participant-restaurant__title-row .status-badge--confirmed", text: /Restaurant confirmed/
    assert_select ".participant-focus-heading", count: 0
    assert_includes response.body, plan.schedule_label
    assert_match "Test Restaurant", response.body
  end

  test "no availability is valid and changing a proposal preserves the time data" do
    plan = create_nomikai(user: @host, time_mode: "vote", scheduled_date: Nomikai.today_in_japan, meal_period: "lunch")
    guest = plan.participants.create!(nickname: "Guest")
    card = plan.nomikai_vibe_cards.create!(position: 1, vibe_card: VibeCard.create!(title: "Lunch", description: "Lunch", active: true, image_url: "/icon.png"))
    guest.swipes.create!(nomikai_vibe_card: card, liked: true)
    get participant_swipes_path(guest.token)
    assert_select 'input[name="participant[available_times][]"][value="12:00"]'
    assert_select 'input[name="participant[available_times][]"][value="19:00"]', count: 0
    post finish_participant_swipes_path(guest.token), params: { participant: { available_times: [""] } }
    assert_empty guest.reload.available_times
    assert guest.time_vote_submitted_at.present?
    plan.update!(matches_found_at: Time.current)
    candidate = plan.candidates.create!(venue: Venue.create!(google_place_id: "lunch-vote-test", name: "Lunch", primary_type: "Restaurant"))
    sign_in @host
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "vote", start_time: "12:00" }
    sign_out @host
    post participant_candidate_votes_path(guest.token), params: { candidate_id: candidate.id, decision_round: plan.reload.decision_round, approved: false }
    assert_equal false, guest.candidate_votes.first.approved?
    sign_in @host
    patch cancel_voting_nomikai_path(plan)
    assert_nil plan.reload.start_time
    assert guest.reload.time_vote_submitted_at.present?
    assert_empty guest.available_times
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "vote", start_time: "13:00" }
    assert_equal "13:00", plan.reload.start_time
    assert_empty guest.candidate_votes
  end

  test "fixed mode retains restaurant-only voting" do
    plan = create_nomikai(user: @host, time_mode: "fixed", scheduled_date: Nomikai.today_in_japan,
      meal_period: "lunch", start_time: "12:00", matches_found_at: Time.current)
    guest = plan.participants.create!(nickname: "Guest", completed_at: Time.current)
    candidate = plan.candidates.create!(venue: Venue.create!(google_place_id: "fixed-vote-test", name: "Lunch", primary_type: "Restaurant"))
    sign_in @host
    patch select_candidate_nomikai_path(plan, candidate_id: candidate.id), params: { decision: "vote" }
    sign_out @host
    get participant_path(guest.token)
    assert_select 'input[name="available_times[]"]', count: 0
    post participant_candidate_votes_path(guest.token), params: { candidate_id: candidate.id, decision_round: plan.reload.decision_round, approved: true }
    assert_equal 1, guest.candidate_votes.count
    assert_nil guest.reload.time_vote_submitted_at
  end
end
