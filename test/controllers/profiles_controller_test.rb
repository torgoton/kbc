require "test_helper"
require "turbo/broadcastable/test_helper"

class ProfilesControllerTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper

  setup do
    post session_url, params: { email_address: "chris@example.com", password: "password" }
  end

  test "profile requires sign in" do
    delete session_url
    get profile_url
    assert_redirected_to new_session_url
  end

  test "shows account info and Profile is first in the menu" do
    get profile_url
    assert_select "#profile-account", /Chris.*chris@example\.com/m
    assert_select ".hamburger-menu li:first-child a[href=?]", profile_path, "Profile"
  end

  test "saves settings without redirecting" do
    patch settings_profile_url, params: { settings: { allow_invites: "0", appear_offline: "1", confirm_end_turn: "1" } }, as: :turbo_stream
    assert_response :success
    assert_match "✓ Saved", response.body
    u = users(:chris).reload
    assert_equal [ false, true, true ], [ u.allow_invites?, u.appear_offline?, u.confirm_end_turn? ]
  end

  test "changing appear offline updates my dot on other people's pages" do
    assert_turbo_stream_broadcasts("presence", count: 1) do
      patch settings_profile_url, params: { settings: { appear_offline: "1" } }, as: :turbo_stream
    end
  end

  test "End turn asks first only when the setting is on" do
    game = games(:game2player)
    get game_url(game)
    assert_select "form[action=?]", end_turn_game_path(game)
    assert_select "[data-turbo-confirm=?]", "End your turn?", count: 0
    users(:chris).update!(preferences: { "confirm_end_turn" => true })
    get game_url(game)
    assert_select "[data-turbo-confirm=?]", "End your turn?"
  end
end
