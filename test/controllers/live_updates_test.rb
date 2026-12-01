require "test_helper"
require "turbo/broadcastable/test_helper"

# Real-time updates: models broadcast over Action Cable (Solid Cable in dev/prod) and
# pages subscribe with signed Turbo stream names. See Nomikai#broadcast_live_update.
class LiveUpdatesTest < ActionDispatch::IntegrationTest
  # turbo-rails only mixes this in once Action Cable has loaded, which a parallel worker may not have done yet.
  include Turbo::Broadcastable::TestHelper

  setup do
    @host = create_host
    @plan = create_nomikai(user: @host, event_date: nil)
    @venue = Venue.create!(google_place_id: "live-venue", name: "Live Izakaya", primary_type: "Izakaya")
    @candidate = @plan.candidates.create!(venue: @venue)
  end

  test "host plan page subscribes to the host stream and morphs on refresh" do
    sign_in @host
    get nomikai_path(@plan)

    assert_select "main.host-lobby[data-controller=live-refresh]"
    assert_stream_source [@plan, :host]
    assert_select 'meta[name="turbo-refresh-method"][content="morph"]'
    assert_select 'meta[name="turbo-refresh-scroll"][content="preserve"]'
  end

  test "Plans card for the ongoing plan subscribes to the host stream" do
    sign_in @host
    get nomikais_path

    assert_select "section.ongoing-card[data-controller=live-refresh]"
    assert_stream_source [@plan, :host]
  end

  test "guest dashboard subscribes to the guest stream and the layout to notifications" do
    guest = join_as_guest

    get participant_path(guest.token)

    assert_select "main.participant-page[data-controller=live-refresh]"
    assert_stream_source [@plan, :guests]
    assert_stream_source [@plan, :notifications]
    assert_no_stream_source [@plan, :host]
  end

  test "swipe deck only listens for notifications, so another plan's change never reloads it" do
    @plan.nomikai_vibe_cards.create!(position: 1, vibe_card: VibeCard.create!(title: "Dinner", description: "Dinner", active: true, image_url: "/icon.png"))
    guest = join_as_guest

    get participant_swipes_path(guest.token)

    assert_response :success
    assert_stream_source [@plan, :notifications]
    assert_no_stream_source [@plan, :guests]
    assert_no_stream_source [@plan, :host]
  end

  test "a guest joining refreshes the host only" do
    assert_turbo_stream_broadcasts [@plan, :host], count: 1 do
      assert_no_turbo_stream_broadcasts [@plan, :guests] do
        join_as_guest
      end
    end
    assert_refresh_broadcast [@plan, :host]
  end

  test "a guest finishing their swipes refreshes the host" do
    card = @plan.nomikai_vibe_cards.create!(position: 1, vibe_card: VibeCard.create!(title: "Dinner", description: "Dinner", active: true, image_url: "/icon.png"))
    guest = @plan.participants.create!(nickname: "Guest 1")
    post participant_swipes_path(guest.token), params: { nomikai_vibe_card_id: card.id, liked: true }

    assert_turbo_stream_broadcasts [@plan, :host], count: 1 do
      post finish_participant_swipes_path(guest.token)
    end
    assert guest.reload.completed_at
  end

  test "opening a vote refreshes host and guests and pings notifications" do
    @plan.participants.create!(nickname: "Guest 1", completed_at: Time.current)
    @plan.update!(matches_found_at: Time.current)
    sign_in @host

    assert_turbo_stream_broadcasts [@plan, :guests], count: 1 do
      assert_turbo_stream_broadcasts [@plan, :notifications], count: 1 do
        patch select_candidate_nomikai_path(@plan, candidate_id: @candidate.id), params: { decision: "vote" }
      end
    end
    assert_refresh_broadcast [@plan, :guests]
    notification = capture_turbo_stream_broadcasts([@plan, :notifications]).last
    assert_equal "plan_update", notification["action"]
  end

  test "a guest vote refreshes the host and the other guests" do
    guest = @plan.participants.create!(nickname: "Guest 1", completed_at: Time.current)
    @plan.participants.create!(nickname: "Guest 2", completed_at: Time.current)
    @plan.update!(matches_found_at: Time.current)
    sign_in @host
    patch select_candidate_nomikai_path(@plan, candidate_id: @candidate.id), params: { decision: "vote" }
    sign_out @host

    assert_turbo_stream_broadcasts [@plan, :host], count: 1 do
      assert_turbo_stream_broadcasts [@plan, :guests], count: 1 do
        post participant_candidate_votes_path(guest.token),
             params: { candidate_id: @candidate.id, decision_round: @plan.reload.decision_round, approved: true }
      end
    end
  end

  test "cancelling the plan reaches everyone" do
    sign_in @host

    assert_turbo_stream_broadcasts [@plan, :host], count: 1 do
      assert_turbo_stream_broadcasts [@plan, :guests], count: 1 do
        patch close_nomikai_path(@plan)
      end
    end
  end

  test "deleting a plan does not fail on its participants' broadcasts" do
    @plan.participants.create!(nickname: "Guest 1")
    sign_in @host

    delete nomikai_path(@plan)

    assert_redirected_to nomikais_path
    assert_not Nomikai.exists?(@plan.id)
  end

  # Polling safety net: live-refresh polls every 15 s and morphs when the signature changes.
  test "host progress signature matches the page and changes when guests join and finish" do
    sign_in @host
    get nomikai_path(@plan)
    rendered = live_refresh_attribute("signature")
    assert_equal progress_nomikai_path(@plan), live_refresh_attribute("url")

    assert_equal rendered, progress_signature
    guest = @plan.participants.create!(nickname: "Guest 1")
    joined = progress_signature
    assert_not_equal rendered, joined
    guest.update!(completed_at: Time.current)
    assert_not_equal joined, progress_signature
  end

  test "Plans card polls the host progress endpoint" do
    sign_in @host
    get nomikais_path

    assert_equal progress_nomikai_path(@plan), live_refresh_attribute("url")
    rendered = live_refresh_attribute("signature")
    assert_equal rendered, progress_signature
  end

  test "another account cannot read a plan's progress" do
    sign_in User.create!(name: "Stranger", email: "stranger@example.com", password: "password123")

    get progress_nomikai_path(@plan), as: :json

    assert_response :not_found
  end

  test "guest dashboard signature matches the page and changes when another guest votes" do
    guest = @plan.participants.create!(nickname: "Guest 1", completed_at: Time.current)
    other = @plan.participants.create!(nickname: "Guest 2", completed_at: Time.current)
    @plan.update!(matches_found_at: Time.current)
    sign_in @host
    patch select_candidate_nomikai_path(@plan, candidate_id: @candidate.id), params: { decision: "vote" }
    sign_out @host

    get participant_path(guest.token)
    rendered = live_refresh_attribute("signature")
    assert_equal participant_path(guest.token, format: :json), live_refresh_attribute("url")
    assert_equal rendered, guest_signature(guest)

    post participant_candidate_votes_path(other.token),
         params: { candidate_id: @candidate.id, decision_round: @plan.reload.decision_round, approved: true }
    assert_not_equal rendered, guest_signature(guest)
  end

  private

  def join_as_guest
    post join_with_code_path(@plan.formatted_join_code), params: { nickname: "Aiko" }
    @plan.participants.find_by!(nickname: "Aiko")
  end

  def signed_stream(streamables)
    Turbo::StreamsChannel.signed_stream_name(streamables)
  end

  def assert_stream_source(streamables)
    assert_select "turbo-cable-stream-source[signed-stream-name=?]", signed_stream(streamables)
  end

  def assert_no_stream_source(streamables)
    assert_select "turbo-cable-stream-source[signed-stream-name=?]", signed_stream(streamables), count: 0
  end

  def live_refresh_attribute(name)
    css_select("[data-controller=live-refresh]").first&.[]("data-live-refresh-#{name}-value")
  end

  def progress_signature
    get progress_nomikai_path(@plan), as: :json
    assert_response :success
    response.parsed_body.fetch("signature")
  end

  def guest_signature(guest)
    get participant_path(guest.token, format: :json)
    assert_response :success
    response.parsed_body.fetch("signature")
  end

  def assert_refresh_broadcast(streamables)
    assert_equal "refresh", capture_turbo_stream_broadcasts(streamables).last&.[]("action")
  end
end
