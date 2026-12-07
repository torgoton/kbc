require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "unauthenticated user should redirect" do
    get dashboard_url
    assert_response :redirect
  end

  test "authenticated user sees dashboard" do
    post session_url, params: { email_address: "chris@example.com", password: "password" }
    get dashboard_url
    assert_response :success
  end

  test "waiting tables list shows each creator's rating badge" do
    post session_url, params: { email_address: "chris@example.com", password: "password" }

    get dashboard_url

    assert_select "td", text: /Paula \(1500\?\)/
  end

  test "waiting tables list shows a speed badge for a timed table" do
    game = Game.create!(state: "waiting", speed: "blitz")
    game.add_player(users(:paula))
    post session_url, params: { email_address: "chris@example.com", password: "password" }

    get dashboard_url

    assert_select ".speed-badge", { text: /Blitz/, count: 1 }
  end

  test "my games list shows a speed badge for a timed game" do
    game = Game.create!(state: "waiting", speed: "normal")
    game.add_player(users(:chris))
    game.add_player(users(:paula))
    game.start
    post session_url, params: { email_address: "chris@example.com", password: "password" }

    get dashboard_url

    assert_select ".speed-badge", text: /Normal/
  end

  test "other games in progress lists playing games I am not in" do
    game = Game.create!(state: "waiting")
    game.add_player(users(:paula))
    game.update!(state: "playing")
    post session_url, params: { email_address: "chris@example.com", password: "password" }

    get dashboard_url

    assert_select "#dashboard-other-games a", text: /Game #{game.id} /
    assert_select "#dashboard-my-games a", text: /Game #{game.id} /, count: 0
  end

  test "a game in progress shows its tiles, goals, tasks and decree; a waiting one shows the chosen options" do
    game = Game.create!(state: "waiting", options: { "decree" => "sometimes" })
    game.add_player(users(:chris))
    game.add_player(users(:paula))
    post session_url, params: { email_address: "chris@example.com", password: "password" }

    get dashboard_url
    assert_select ".game-options", text: "Expansions: None · Decree: Sometimes (50%)"

    game.start
    game.update!(goals: %w[castles fishermen], tasks: %w[compass_points], decree: { "name" => "native_soil" })
    game.moves.find_by!(action: "populate_boards").update!(payload: { "tiles" =>
      %w[OasisTile FarmTile OasisTile DonationDesertTile].map { |klass| { "klass" => klass } } })

    get dashboard_url
    assert_select ".game-options",
      text: "Tiles: Oasis, Farm, Donation Desert · Goals: Castles, Fishermen · Tasks: Compass Points · Decree: Native Soil"
    assert_select ".game-options", text: /Sometimes/, count: 0

    game.update!(tasks: [], decree: nil)
    get dashboard_url
    assert_select ".game-options", text: "Tiles: Oasis, Farm, Donation Desert · Goals: Castles, Fishermen · Decree: None"
  end
end
