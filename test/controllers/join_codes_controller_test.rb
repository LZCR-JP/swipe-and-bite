require "test_helper"

class JoinCodesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @nomikai = create_nomikai
  end

  test "shows the code entry page" do
    get join_code_path
    assert_response :success
  end

  test "valid code redirects to the participant form without exposing the share token" do
    post join_code_path, params: { code: @nomikai.join_code.downcase }

    assert_redirected_to join_with_code_path(@nomikai.formatted_join_code)
    follow_redirect!
    assert_response :success
    assert_no_match @nomikai.share_token, response.body
  end

  test "unknown code shows an error" do
    post join_code_path, params: { code: "SWIPE-ZZZZZZ" }

    assert_response :unprocessable_entity
    assert_match "find an event with that code", response.body
  end

  test "closed event shows an error" do
    @nomikai.update!(status: "closed")
    post join_code_path, params: { code: @nomikai.formatted_join_code }

    assert_response :unprocessable_entity
    assert_match "no longer accepting", response.body
  end

  test "joining with a code creates a participant" do
    assert_difference -> { @nomikai.participants.count }, 1 do
      post join_with_code_path(@nomikai.formatted_join_code),
           params: { participant: { nickname: "Aiko", budget_max: 4000 } }
    end
    participant = @nomikai.participants.last
    assert_equal "Guest 1", participant.nickname
    assert_nil participant.budget_max
    assert_redirected_to participant_swipes_path(participant.token)
  end

  test "the code page posts a code param through the digit boxes" do
    get join_code_path
    assert_select "form[action=?][method=post]", join_code_path do
      assert_select "input[type=hidden][name=code]"
      assert_select "input.sb-code__digit[maxlength='1'][inputmode=numeric]", count: 4
      assert_select "input.sb-code__digit[name]", count: 0
      assert_select "input.sb-code__digit[autocomplete='one-time-code']", count: 1
    end
  end

  test "preview returns only the public plan summary" do
    @nomikai.user.update!(name: "Lance")
    get join_code_preview_path(code: @nomikai.join_code)

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    body = response.parsed_body
    assert_equal %w[host_name location meal people starts_at when_label], body.keys.sort
    assert_equal "dinner", body["meal"]
    assert_equal "Shibuya", body["location"]
    assert_equal "Lance", body["host_name"]
    assert_equal @nomikai.group_size, body["people"]
    [@nomikai.share_token, @nomikai.user.email].each do |secret|
      assert_no_match secret, response.body
    end
  end

  test "preview never falls back to the host's email" do
    @nomikai.user.update_columns(name: "")
    get join_code_preview_path(code: @nomikai.join_code)

    assert_nil response.parsed_body["host_name"]
    assert_not_includes response.parsed_body.values, @nomikai.user.email.split("@").first
  end

  test "preview of an unknown code is a 404" do
    unused = (0..9999).map { |n| format("%04d", n) }.find { |c| !Nomikai.exists?(join_code: c) }; get join_code_preview_path(code: unused)
    assert_response :not_found
    assert_equal({ "error" => "not_found" }, response.parsed_body)
  end

  test "preview of a closed plan says it is closed" do
    @nomikai.update!(status: "closed")
    get join_code_preview_path(code: @nomikai.join_code)

    assert_response :gone
    assert_equal "closed", response.parsed_body["error"]
  end

  test "a regenerated code no longer works" do
    old_code = @nomikai.formatted_join_code
    @nomikai.regenerate_join_code!

    get join_with_code_path(old_code)
    assert_redirected_to join_code_path
  end
end
