require "test_helper"
require "turbo/broadcastable/test_helper"

class ProfilesControllerTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper

  setup do
    @vapid = ENV["VAPID_PUBLIC_KEY"]
    ENV["VAPID_PUBLIC_KEY"] = "BPublicKey="
    post session_url, params: { email_address: "chris@example.com", password: "password" }
  end

  teardown { ENV["VAPID_PUBLIC_KEY"] = @vapid }

  test "push boxes are wired to the browser, and disabled when the server has no keys" do
    get profile_url
    assert_select "[data-controller=push][data-push-key-value=BPublicKey]"
    ENV["VAPID_PUBLIC_KEY"] = nil
    get profile_url
    assert_select "input[name='push[events][]'][value=chat][disabled]"
    assert_select "input[name='push[endpoint]']", count: 0
  end

  test "the service worker is served to signed-out browsers too" do
    delete session_url
    get "/service-worker"
    assert_response :success
    assert_match "showNotification", response.body
    assert_match "javascript", response.media_type
  end

  test "completed games are listed on the profile, with their setup, and not on the dashboard" do
    game = games(:completed_game)
    game.update!(goals: %w[castles fishermen], decree: { "name" => "ferry" })
    game.moves.create!(order: 1, action: "populate_boards", message: "Tiles placed",
      payload: { "tiles" => [ { "klass" => "FarmTile" } ] }, deliberate: false, reversible: false)
    post session_url, params: { email_address: "chris@example.com", password: "password" }

    get profile_url
    assert_select "#profile-completed-games" do
      assert_select "h2", "Completed Games"
      assert_select "a.game-row[href=?]", game_path(game)
      assert_select ".game-options", text: "Tiles: Farm · Goals: Castles, Fishermen · Decree: Ferry"
    end

    get dashboard_url
    assert_select "h2", text: "Completed Games", count: 0
    assert_select "a[href=?]", game_path(game), count: 0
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
    patch settings_profile_url, params: { settings: { allow_invites: "0", appear_offline: "1", confirm_end_turn: "always" } }, as: :turbo_stream
    assert_response :success
    assert_match "✓ Saved", response.body
    u = users(:chris).reload
    assert_equal [ false, true, "always" ], [ u.allow_invites?, u.appear_offline?, u.confirm_end_turn ]
  end

  test "moves animate unless I turn it off" do
    assert users(:chris).animate_moves?
    patch settings_profile_url, params: { settings: { animate_moves: "0" } }, as: :turbo_stream
    assert_not users(:chris).reload.animate_moves?
  end

  test "changing appear offline updates my dot on other people's pages" do
    assert_turbo_stream_broadcasts("presence", count: 1) do
      patch settings_profile_url, params: { settings: { appear_offline: "1" } }, as: :turbo_stream
    end
  end

  test "End turn confirmation follows the setting and counts unspent tiles" do
    game = games(:game2player)
    confirm = lambda do |setting|
      users(:chris).update!(preferences: setting ? { "confirm_end_turn" => setting } : {})
      get game_url(game)
      assert_select "form[action=?]", end_turn_game_path(game)
      css_select("[data-turbo-confirm]").map { |e| e["data-turbo-confirm"] }.grep(/\AEnd/)
    end
    assert_empty confirm.(nil)
    assert_equal [ "End your turn?" ], confirm.("always")

    cathedral = { "klass" => "CathedralTile", "used" => false }
    game.current_player.update!(tiles: [ cathedral ])
    assert_equal [ "End turn with 1 unspent tile?" ], confirm.(nil)
    assert_empty confirm.("never")

    # Outpost counts only while there is a move to undo.
    game.current_player.update!(tiles: [ cathedral, { "klass" => "OutpostTile", "used" => false } ])
    assert_equal [ "End turn with 1 unspent tile?" ], confirm.("always")
    game.moves.create!(order: game.moves.maximum(:order).to_i + 1, game_player: game.current_player,
                       action: "build", deliberate: true, reversible: true)
    assert_equal [ "End turn with 2 unspent tiles?" ], confirm.("unspent")
  end

  test "saves game defaults, including decree None, and New Game pre-fills them" do
    patch game_defaults_profile_url, params: { game: { speed: "blitz",
      options: { expansions: [ "harvest" ], temple: "always", decree: "" } } }, as: :turbo_stream
    assert_match "✓ Saved", response.body
    get new_game_url
    assert_select "select#game_speed option[selected][value=blitz]"
    assert_select "#game_options_expansions_harvest[checked]"
    assert_select "#game_options_expansions_nomads[checked]", count: 0
    assert_select "#pool_boards_8[disabled]"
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

  DEVICE = { endpoint: "https://web.push.apple.com/abc", p256dh: "k", auth: "a" }.freeze

  def save_notifications(email: [], push: nil)
    params = { settings: { allow_invites: "1" }, email_events: [ "" ] + email }
    params[:push] = push if push
    patch settings_profile_url, params:, as: :turbo_stream
  end

  test "notification table has live push and email boxes and disabled SMS and Pushover" do
    get profile_url
    Notifier::EVENTS.each_key do |event|
      assert_select "input[name='email_events[]'][value=#{event}]:not([checked])"
      assert_select "input[name='push[events][]'][value=#{event}]:not([checked])"
    end
    assert_select "#profile-settings th", "Push (this device)"
    assert_select "#profile-settings td input[type=checkbox][disabled]", Notifier::EVENTS.size * 2
  end

  test "saves email and push choices; unknown events dropped" do
    save_notifications(email: %w[your_turn bogus], push: DEVICE.merge(events: [ "", "chat", "bogus" ]))
    assert_match "✓ Saved", response.body
    assert users(:chris).reload.email?("your_turn")
    assert_not users(:chris).email?("bogus")
    assert_equal [ "chat" ], users(:chris).push_subscriptions.sole.events
    get profile_url
    assert_select "input[name='push[events][]'][value=chat][checked]"
    assert_select "input[name='push[endpoint]'][value=?]", DEVICE[:endpoint]
  end

  test "unticking every push box removes this device" do
    save_notifications(push: DEVICE.merge(events: [ "chat" ]))
    save_notifications(push: DEVICE.merge(events: [ "" ]))
    assert_empty users(:chris).push_subscriptions
  end

  test "push without a registered browser or from an unknown service is refused" do
    [ { endpoint: "", p256dh: "", auth: "" }, DEVICE.merge(endpoint: "https://evil.example/x") ].each do |device|
      save_notifications(push: device.merge(events: [ "chat" ]))
      assert_response :unprocessable_content
      assert_empty users(:chris).push_subscriptions
    end
  end

  test "a browser moves to whoever signs in on it" do
    users(:paula).sessions.create!.create_push_subscription!(**DEVICE, events: [ "chat" ])
    save_notifications(push: DEVICE.merge(events: [ "invited" ]))
    assert_empty users(:paula).push_subscriptions
    assert_equal [ "invited" ], users(:chris).push_subscriptions.sole.events
  end

  test "logging out removes this device's push choices" do
    save_notifications(push: DEVICE.merge(events: [ "chat" ]))
    assert_difference("PushSubscription.count", -1) { delete session_url }
  end

  test "send test uses the saved channels, push to this device only" do
    post test_notification_profile_url, as: :turbo_stream
    assert_match "Turn on a notification and save first", response.body

    users(:chris).sessions.create!.create_push_subscription!(**DEVICE.merge(endpoint: "https://web.push.apple.com/other"), events: [ "chat" ])
    save_notifications(email: [ "chat" ], push: DEVICE.merge(events: [ "chat" ]))
    assert_enqueued_emails(1) do
      assert_enqueued_jobs(1, only: PushNotificationJob) { post test_notification_profile_url, as: :turbo_stream }
    end
    assert_match "✓ Test sent", response.body
    get profile_url
    assert_select "form[action=?]", test_notification_profile_path
  end

  test "send test with email only enqueues the email and no push" do
    save_notifications(email: [ "chat" ])
    assert_enqueued_emails(1) do
      assert_no_enqueued_jobs(only: PushNotificationJob) { post test_notification_profile_url, as: :turbo_stream }
    end
    assert_match "✓ Test sent", response.body
  end
end
