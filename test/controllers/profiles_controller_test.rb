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

  test "shows the stats row and rating history" do
    get profile_url
    assert_select "#profile-stats th", "Peak"
    assert_select "#profile-stats svg, #profile-stats p"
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

  test "saves game defaults, including decree None, and New Game pre-fills them" do
    patch game_defaults_profile_url, params: { game: { speed: "blitz",
      options: { expansions: [ "harvest" ], temple: "always", decree: "" } } }, as: :turbo_stream
    assert_match "✓ Saved", response.body
    get new_game_url
    assert_select "select#game_speed option[selected][value=blitz]"
    assert_select "#game_options_expansions_harvest[checked]"
    assert_select "#game_options_expansions_nomads[checked]", count: 0
    assert_select "#game_options_nomads_sword[disabled]"
    assert_select "select#game_options_decree option[selected][value='']"
  end

  test "unknown default values are not stored" do
    patch game_defaults_profile_url, params: { game: { speed: "warp",
      options: { expansions: [ "bogus" ], temple: "sometimes", decree: "bogus" } } }, as: :turbo_stream
    d = users(:chris).reload.game_defaults
    assert_equal [ "", [], "allowed" ], d.values_at("speed", "expansions", "temple")
    assert_equal "", d["decree"]
  end

  test "stale saved defaults still render New Game" do
    users(:chris).update!(preferences: { "game_defaults" => { "expansions" => [ "gone" ], "decree" => "gone", "speed" => "gone" } })
    get new_game_url
    assert_response :success
  end

  test "a saved Real Time default falls back to Untimed at the table limit" do
    users(:chris).update!(preferences: { "game_defaults" => { "speed" => "realtime" } })
    get new_game_url
    assert_select "select#game_speed option[selected][value=realtime]"
    User::REALTIME_TABLE_LIMIT.times do
      Game.create!(state: "waiting", realtime: true).players << users(:chris)
    end
    get new_game_url
    assert_select "select#game_speed option[selected][value=realtime]", count: 0
  end

  def change_password(current:, new:, confirm: new)
    patch password_profile_url, params: { current_password: current, password: new, password_confirmation: confirm }, as: :turbo_stream
  end

  test "rejects a bad password change and keeps the old password" do
    [ [ "wrong", "newsecret", "newsecret" ], [ "password", "", "" ], [ "password", "newsecret", "other" ], [ "password", "a" * 73, "a" * 73 ] ].each do |current, new, confirm|
      change_password(current:, new:, confirm:)
      assert_response :unprocessable_content
      assert_match "✗", response.body
      assert users(:chris).reload.authenticate("password")
    end
  end

  test "changes the password and signs out other sessions only" do
    other = users(:chris).sessions.create!
    change_password(current: "password", new: "newsecret")
    assert_match "✓ Saved", response.body
    assert users(:chris).reload.authenticate("newsecret")
    assert_not Session.exists?(other.id)
    get profile_url
    assert_response :success
  end

  test "the table limit does not hide or lose a saved Real Time default on the profile" do
    users(:chris).update!(preferences: { "game_defaults" => { "speed" => "realtime" } })
    User::REALTIME_TABLE_LIMIT.times do
      Game.create!(state: "waiting", realtime: true).players << users(:chris)
    end
    get profile_url
    assert_select "select#game_speed option[selected][value=realtime]"
    assert_select "select#game_speed option[value=realtime][disabled]", count: 0
  end
end
