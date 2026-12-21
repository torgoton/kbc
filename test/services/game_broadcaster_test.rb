require "test_helper"
require "turbo/broadcastable/test_helper"

class GameBroadcasterTest < ActiveSupport::TestCase
  include Turbo::Broadcastable::TestHelper

  test "dashboard sends to each participant's user channel" do
    game = games(:game2player)
    chris = users(:chris)
    paula = users(:paula)

    assert_turbo_stream_broadcasts("user_#{chris.id}") do
      assert_turbo_stream_broadcasts("user_#{paula.id}") do
        GameBroadcaster.new(game).dashboard
      end
    end
  end

  test "game_update leaves dashboards alone when the turn has not passed" do
    game = Game.find(games(:game2player).id)
    game.update!(mandatory_count: 1)

    User.where(approved: true).each do |user|
      assert_no_turbo_stream_broadcasts("user_#{user.id}") { GameBroadcaster.new(game).game_update }
    end
  end

  test "game_update points each player's open games at their next turn when the turn passes" do
    game = Game.find(games(:game2player).id)
    game.update!(current_player: game_players(:paula))

    GameBroadcaster.new(game).game_update

    chris_sent = capture_turbo_stream_broadcasts("user_#{users(:chris).id}_next_game")
    assert_equal [ [ "update", "next-game" ] ], chris_sent.map { |e| [ e["action"], e["target"] ] }
    assert_empty chris_sent.first.css("template form"), "Chris has no turn anywhere now"

    paula_sent = capture_turbo_stream_broadcasts("user_#{users(:paula).id}_next_game")
    lowest = [ game, games(:paula_turn_game), games(:paula_jules_game) ].min_by(&:id)
    assert_equal "/games/#{lowest.id}", paula_sent.first.at_css("template form")["action"]
  end

  test "a move within a turn redraws only the current player's end-turn area" do
    game = Game.find(games(:game2player).id)
    game.update!(mandatory_count: 1)

    GameBroadcaster.new(game).game_update

    end_turn_targets = ->(gp) {
      capture_turbo_stream_broadcasts("game_player_#{gp.id}_private").count { |e| e["target"] == "end-turn-area" }
    }
    assert_equal 1, end_turn_targets.(game_players(:chris))
    assert_equal 0, end_turn_targets.(game_players(:paula))
  end

  test "when the turn passes every player's end-turn area is redrawn" do
    game = Game.find(games(:game2player).id)
    game.update!(current_player: game_players(:paula))

    GameBroadcaster.new(game).game_update

    [ game_players(:chris), game_players(:paula) ].each do |gp|
      targets = capture_turbo_stream_broadcasts("game_player_#{gp.id}_private").map { |e| e["target"] }
      assert_includes targets, "end-turn-area", gp.player.handle
    end
  end

  test "game_update leaves Next Game alone when the turn has not passed" do
    game = Game.find(games(:game2player).id)
    game.update!(mandatory_count: 1)

    GameBroadcaster.new(game).game_update

    assert_no_turbo_stream_broadcasts("user_#{users(:chris).id}_next_game")
  end

  test "game_update replaces just this game's dashboard row when the turn passes" do
    game = Game.find(games(:game2player).id)
    game.update!(current_player: game_players(:paula))

    GameBroadcaster.new(game).game_update

    row_id = "dashboard_row_game_#{game.id}"
    { users(:chris) => false, users(:paula) => true }.each do |user, my_turn|
      sent = capture_turbo_stream_broadcasts("user_#{user.id}")
      assert_equal [ [ "replace", row_id ] ], sent.map { |e| [ e["action"], e["target"] ] }
      row = sent.first.at_css("template ##{row_id}")
      assert_equal my_turn, row["class"].include?("my-turn"), "#{user.handle}'s row"
      assert_includes row.text, game.turn_state
    end
    (User.where(approved: true) - game.players).each { |user| assert_no_turbo_stream_broadcasts("user_#{user.id}") }
  end

  test "game_update resends the players' whole game lists when the game ends" do
    game = Game.find(games(:game2player).id)
    game.update!(state: "completed", current_player: game_players(:paula))

    GameBroadcaster.new(game).game_update

    targets = capture_turbo_stream_broadcasts("user_#{users(:chris).id}").map { |e| e["target"] }
    assert_equal [ "dashboard-my-games" ], targets
  end

  test "the dashboard gives each of my games a row a broadcast can replace" do
    html = ApplicationController.render(partial: "dashboard/my_games",
      locals: { games: users(:chris).my_games, viewer: users(:chris) })
    users(:chris).my_games.each { |game| assert_includes html, %(id="dashboard_row_game_#{game.id}") }
  end

  test "game_update query count does not grow with users or open tables" do
    freeze_time # online checks are cached per second; a run crossing a second would query again
    game = Game.find(games(:game2player).id)
    count = lambda do
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        Game.cache { GameBroadcaster.new(Game.find(game.id)).game_update }
      end
      queries
    end
    count.call # fill in stored round scores
    before = count.call
    3.times do |i|
      user = User.create!(email_address: "extra#{i}@example.com", handle: "extra#{i}", password: "password", approved: true)
      Game.new(state: "waiting").tap { |g| g.add_player(user) }.save!
    end

    assert_equal before, count.call
    assert_operator before, :<=, 20
  end

  test "an opponent and an observer are sent the same masked panel" do
    game = games(:game2player)
    chris, paula = game_players(:chris), game_players(:paula)
    paula.update!(hand: [ "D" ])
    game.update!(current_player: chris)

    GameBroadcaster.new(game).game_update

    panel = ->(stream) { capture_turbo_stream_broadcasts(stream).find { |e| e["target"] == "game_player_#{paula.id}" }.to_s }
    assert_equal panel.call("game_player_#{paula.id}"), panel.call("game_player_#{chris.id}_private")
    assert_not_includes panel.call("game_player_#{chris.id}_private"), "card-D"
    assert_includes panel.call("game_player_#{paula.id}_private"), "card-D"
  end

  test "game_update does not publish personalized player panels to the public game stream" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.moves.create!(
      game_player: chris,
      action: "build",
      order: 1,
      deliberate: true,
      reversible: true
    )

    broadcasts = capture_turbo_stream_broadcasts("game_#{game.id}") do
      GameBroadcaster.new(game).game_update
    end

    assert broadcasts.none? { |broadcast| broadcast.to_s.include?(%(target="game_player_#{chris.id}")) },
      "public game stream must not overwrite Chris's private player panel"
  end

  test "game_update sends each user a private personalized player area" do
    game = games(:game2player)
    chris = game_players(:chris)
    paula = game_players(:paula)
    game.update!(
      boards: [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ],
      board_contents: BoardState.new,
      mandatory_count: 0,
      current_action: { "type" => "mandatory" }
    )
    chris.update!(
      hand: [ "T" ],
      tiles: [
        { "klass" => "OasisTile", "from" => "[2, 7]", "used" => false }
      ]
    )
    game.moves.create!(
      game_player: chris,
      action: "build",
      order: 1,
      deliberate: true,
      reversible: true
    )

    broadcasts = capture_turbo_stream_broadcasts("game_player_#{chris.id}_private") do
      GameBroadcaster.new(game).game_update
    end

    chris_panel = broadcasts.find { |broadcast| broadcast.to_s.include?(%(target="game_player_#{chris.id}")) }
    paula_panel = broadcasts.find { |broadcast| broadcast.to_s.include?(%(target="game_player_#{paula.id}")) }

    assert chris_panel, "expected Chris's private stream to update his own panel"
    assert paula_panel, "expected Chris's private stream to update Paula's opponent panel"
    assert_includes chris_panel.to_s, "Undo"
    assert_not_includes paula_panel.to_s, "Undo"
    assert_includes chris_panel.to_s, %(action="/games/#{game.id}/select_action")
    assert_includes chris_panel.to_s, "tile-activatable"
    assert_includes chris_panel.to_s, "card-T"
    assert_not_includes chris_panel.to_s, "card-Z"
  end

  test "game_update sends observers a masked public player panel per player" do
    # paula_jules_game: chris is not a player, so chris only ever gets the public per-player channels.
    game = games(:paula_jules_game)
    paula = game_players(:paula_in_paula_jules_game)
    jules = game_players(:jules_in_paula_jules_game)
    paula.update!(hand: [ "D" ])
    jules.update!(hand: [ "M" ])
    game.update!(current_player: jules)

    paula_broadcasts = capture_turbo_stream_broadcasts("game_player_#{paula.id}") do
      GameBroadcaster.new(game).game_update
    end
    jules_broadcasts = capture_turbo_stream_broadcasts("game_player_#{jules.id}") do
      GameBroadcaster.new(game).game_update
    end

    paula_panel = paula_broadcasts.find { |broadcast| broadcast.to_s.include?(%(target="game_player_#{paula.id}")) }
    jules_panel = jules_broadcasts.find { |broadcast| broadcast.to_s.include?(%(target="game_player_#{jules.id}")) }

    assert paula_panel, "expected the public channel to update paula's panel for observers"
    assert jules_panel, "expected the public channel to update jules's panel for observers"
    # paula is not the current player: her card must stay masked to observers, even as turns change live.
    assert_not_includes paula_panel.to_s, "card-D"
    assert_includes paula_panel.to_s, "card-Z"
    # jules is the current player: her card is publicly displayed live.
    assert_includes jules_panel.to_s, "card-M"
  end

  test "sound emits a play_sound turbo stream to the game channel" do
    game = games(:game2player)
    broadcasts = capture_turbo_stream_broadcasts("game_#{game.id}") do
      GameBroadcaster.new(game).sound("undo")
    end
    assert broadcasts.any? { |b| b.to_s.include?(%(action="play_sound")) && b.to_s.include?(%(key="undo")) },
      "expected a play_sound[key=undo] broadcast, got: #{broadcasts.inspect}"
  end

  test "sound refuses keys containing HTML-hostile characters" do
    game = games(:game2player)
    [ %(a"b), "a<b", "a>b", "a/b", "a b", "a\nb", "a.b", "a1b", "" ].each do |hostile|
      assert_no_turbo_stream_broadcasts("game_#{game.id}") do
        GameBroadcaster.new(game).sound(hostile)
      end
    end
  end
end
