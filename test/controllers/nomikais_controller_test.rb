require "test_helper"

class NomikaisControllerTest < ActionDispatch::IntegrationTest
  setup do
    @host = create_host
    sign_in @host
    @gathering = create_nomikai(user: @host, event_date: nil)
  end

  test "ongoing gathering blocks another create" do
    get new_nomikai_path
    assert_redirected_to nomikai_path(@gathering)
    assert_no_difference "Nomikai.count" do
      post nomikais_path, params: { nomikai: { area: "Ginza", group_size: 4, meal_period: "lunch", budget_per_person: 3000 } }
    end
    assert_redirected_to nomikai_path(@gathering)
  end

  test "cancel removes gathering from ongoing and history" do
    patch close_nomikai_path(@gathering)
    assert_redirected_to new_nomikai_path
    assert_not @gathering.reload.ongoing?
    assert_not @gathering.finished?
    get nomikais_path
    assert_select ".ongoing-card", count: 0
    assert_select ".gathering-history__row", count: 0
  end

  test "finished gathering appears in history and does not block creation screen" do
    @gathering.update!(status: "closed", matches_found_at: Time.current, decision_state: "legacy")
    get nomikais_path
    assert_select ".ongoing-card", count: 0
    assert_select ".gathering-history__row", count: 1
    get new_nomikai_path
    assert_select ".meeting-create", count: 1
  end

  test "history uses the confirmed restaurant name and falls back for older plans" do
    @gathering.update!(matches_found_at: Time.current)
    venue = Venue.create!(google_place_id: "history-picked-venue", name: "Selected Restaurant")
    @gathering.candidates.create!(venue: venue, selected: true)
    get nomikais_path
    assert_select ".ongoing-card h2", text: "Dinner plan"
    assert_select "[data-controller=history-photo]", count: 0

    @gathering.confirm_restaurant!
    legacy = create_nomikai(user: @host, event_date: nil, meal_period: "lunch", status: "closed", decision_state: "legacy", matches_found_at: Time.current)
    get nomikais_path
    assert_select "a.gathering-history__row[href=?] strong", nomikai_path(@gathering), text: "Selected Restaurant"
    assert_select "a.gathering-history__row[href=?] strong", nomikai_path(legacy), text: "Lunch plan"
    assert_select "[data-history-photo-url-value=?]", confirmation_photo_nomikai_path(@gathering, format: :json), count: 1
    assert_select "a.gathering-history__row[href=?] img[data-history-photo-target=image]", nomikai_path(@gathering), count: 1
    assert_select "a.gathering-history__row[href=?] img", nomikai_path(legacy), count: 0
  end

  test "cannot request matches with no completed responses" do
    post recommendations_nomikai_path(@gathering)
    assert_redirected_to nomikai_path(@gathering)
    assert @gathering.reload.ongoing?
  end

  test "host lobby shows the join code instead of the retired email invite form" do
    @gathering.invitations.create!(email: "aiko@example.com", sent_at: Time.current)

    get nomikai_path(@gathering)
    assert_response :success
    assert_select "input.host-lobby__code[value=?]", @gathering.formatted_join_code, count: 1
    assert_select "form[action=?] button.host-lobby__swipe", start_host_swipes_nomikai_path(@gathering), count: 1
    assert_select "input[name=emails]", count: 0
    assert_no_match "aiko@example.com", response.body
    assert_select ".gathering-status .status-badge--collecting", text: /Collecting swipes/

    get nomikais_path
    assert_select ".ongoing-card .status-badge--collecting", text: /In progress/
  end

  test "host can share the invite and the participant panel reflects new responses" do
    get nomikai_path(@gathering)
    assert_response :success
    assert_select 'button[data-action="invite-share#share"]', text: /Share invite/
    assert_select '.plan-crew__avatar.is-empty', count: 3
    assert_select '.plan-crew .host-lobby__section-head p', text: '1 of 4 joined · host included'
    assert_select '.plan-crew__caption strong', text: 'Waiting for 3 friends to join'
    assert_select '.plan-crew .host-lobby__progress-label strong', text: '0 / 4'
    assert_select 'button.host-lobby__primary[disabled]', text: 'Find restaurants'

    # The page re-renders itself when a live refresh arrives (see LiveUpdatesTest).
    @gathering.participants.create!(nickname: 'Guest 1', completed_at: Time.current)
    get nomikai_path(@gathering)
    assert_select '.plan-crew__avatar.is-ready', count: 1
    assert_select 'button.host-lobby__primary:not([disabled])', text: 'Find restaurants'
    assert_select '[role=status]', text: /2 of 4 joined, host included, 1 of 4 people finished swiping/

    @gathering.participants.create!(user: @host, nickname: @host.name, completed_at: Time.current)
    get nomikai_path(@gathering)
    assert_select '.plan-crew__avatar.is-empty', count: 2
    assert_select '.plan-crew .host-lobby__section-head p', text: '2 of 4 joined · host included'
    assert_select '.plan-crew__caption strong', text: 'Waiting for 2 friends to join'
    assert_select '.plan-crew .host-lobby__progress-label strong', text: '2 / 4'
  end

  test "host starting swipes before any guest still counts as one joined" do
    post start_host_swipes_nomikai_path(@gathering)
    assert @gathering.participants.exists?(user: @host)

    get nomikai_path(@gathering)
    assert_select '.plan-crew .host-lobby__section-head p', text: '1 of 4 joined · host included'
    assert_select '.plan-crew__avatar.is-host', count: 1
    assert_select '.plan-crew__avatar.is-empty', count: 3
  end

  test "confirmed page lists all joined guests and the host once without RSVP" do
    venue = Venue.create!(google_place_id: "test-crew-venue", name: "Test Izakaya", primary_type: "Izakaya")
    @gathering.candidates.create!(venue: venue, selected: true)
    @gathering.update!(matches_found_at: Time.current)
    @gathering.participants.create!(user: @host, nickname: @host.name, completed_at: Time.current)
    haruto = @gathering.participants.create!(nickname: "Haruto", completed_at: Time.current)
    @gathering.participants.create!(nickname: "Yui")
    # Old RSVP data must not filter the new list or be erased on confirmation.
    haruto.update!(attendance: "declined", attendance_responded_at: Time.current)
    @gathering.confirm_restaurant!

    get nomikai_path(@gathering)
    assert_response :success
    assert_select "h2#crew-heading", text: "Your crew (3)"
    assert_select "section[aria-labelledby=crew-heading] .host-lobby__person", count: 3
    assert_select "section[aria-labelledby=crew-heading] .host-lobby__person strong", text: @host.name, count: 1
    assert_select "section[aria-labelledby=crew-heading] .host-lobby__person strong", text: "Haruto", count: 1
    assert_select "section[aria-labelledby=crew-heading] .host-lobby__person strong", text: "Yui", count: 1
    assert_select ".host-lobby__rsvp-count, #declined-heading", count: 0
    assert_equal "declined", haruto.reload.attendance
  end

  test "long confirmed crew list keeps extra guests behind show all" do
    @gathering.update!(group_size: 8, matches_found_at: Time.current)
    venue = Venue.create!(google_place_id: "long-crew-venue", name: "Test Izakaya", primary_type: "Izakaya")
    @gathering.candidates.create!(venue: venue, selected: true)
    7.times { |i| @gathering.participants.create!(nickname: "Guest #{i + 1}") }
    @gathering.confirm_restaurant!

    get nomikai_path(@gathering)
    assert_response :success
    assert_select "h2#crew-heading", text: "Your crew (8)"
    assert_select "section[aria-labelledby=crew-heading] > .host-lobby__people .host-lobby__person", count: 5
    assert_select "section[aria-labelledby=crew-heading] details .host-lobby__person", count: 3
    assert_select "section[aria-labelledby=crew-heading] summary .plan-crew__when-closed", text: "Show all 8"
  end

end
