require "test_helper"
require "turbo/broadcastable/test_helper"

class GamesControllerTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper

  setup do
    post session_url, params: { email_address: "chris@example.com", password: "password" }
  end

  test "replay is JSON for a player, and not found for anyone else" do
    get replay_game_url(games(:game2player))
    assert_equal({ "start" => [], "panels" => {}, "steps" => [] }, response.parsed_body)

    get replay_game_url(games(:paula_jules_game))
    assert_response :not_found
  end

  test "hexes adjacent to a warrior render with the warrior-blocked class" do
    game = games(:game2player)
    game.board_contents = BoardState.new.tap { |s| s.place_warrior(5, 4, 0) }
    game.save!

    get game_url(game)

    assert_select "#map-cell-5-5.warrior-blocked"
    assert_select "#map-cell-0-0.warrior-blocked", count: 0
  end

  test "game show includes a tile element for the mandatory action" do
    game = games(:game2player)
    chris = game_players(:chris)
    chris.tiles = [ { "klass" => "MandatoryTile", "used" => false } ]
    chris.save

    get game_url(game)

    assert_select ".tile-container.mandatory"
  end

  test "mandatory tile renders as tile-used when the turn is endable" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.mandatory_count = 0
    game.save
    chris.tiles = [ { "klass" => "MandatoryTile", "used" => false } ]
    chris.save

    get game_url(game)

    assert_select ".player-tile.tile-used .tile-container.mandatory"
  end

  test "mandatory tile does not render as tile-used when mandatory builds remain" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.mandatory_count = 3
    game.save
    chris.tiles = [ { "klass" => "MandatoryTile", "used" => false } ]
    chris.save

    get game_url(game)

    assert_select ".player-tile.tile-used .tile-container.mandatory", count: 0
  end

  test "game show renders a system log entry (no game_player) as a system move" do
    game = games(:game2player)
    game.moves.create!(game_player: nil, action: "end_game", message: "Game ended.", order: 1)

    get game_url(game)

    assert_select ".move.system", text: "Game ended."
  end

  test "the current player's active tile shows as tile-active to other players" do
    # paula_turn_game: paula is the current player; chris (logged in) is watching.
    game = games(:paula_turn_game)
    game.update!(current_action: { "type" => "farm" })
    game_players(:paula_in_paula_turn_game).update!(tiles: [ { "klass" => "FarmTile", "used" => false } ])
    game_players(:chris_in_paula_turn_game).update!(tiles: [ { "klass" => "FarmTile", "used" => false } ])

    get game_url(game)

    # Only the current player's (paula's) farm tile is active, not the observer's own.
    assert_select ".player-tile.tile-active .tile-container.farm", count: 1
  end

  test "observer viewing a game they're not in only sees the current player's terrain card" do
    # chris is logged in but is not a player in paula_jules_game.
    game = games(:paula_jules_game)
    paula = game_players(:paula_in_paula_jules_game)
    jules = game_players(:jules_in_paula_jules_game)
    paula.update!(hand: [ "D" ])
    jules.update!(hand: [ "M" ])
    game.update!(current_player: jules)

    get game_url(game)

    # jules is the current player: their card is publicly displayed per the rules.
    assert_select ".player-card.card-M"
    # paula is not the current player and chris is not paula: her card must stay hidden.
    assert_select ".player-card.card-D", count: 0
  end

  test "a Canoe reactor's terrain card is hidden; the interrupted player's card shows" do
    post session_url, params: { email_address: "chris@example.com", password: "password" }
    game = games(:game2player)
    chris = game_players(:chris)
    paula = game_players(:paula)
    chris.update!(hand: [ "T" ])
    paula.update!(hand: [ "D" ])
    game.update!(current_player: paula, turn_phase: TurnPhase::CanoePhase.new,
                 interrupts: [ { "return_order" => chris.order, "return_action" => {}, "queue" => [] } ])

    get game_url(game)

    assert_select ".player-card.card-T"
    assert_select ".player-card.card-D", count: 0

    game.update!(interrupts: [ { "return_order" => paula.order, "return_action" => {}, "queue" => [] } ])
    get game_url(game)
    assert_select ".player-card.card-D"
  end

  test "common resources show the card Scouts removed from the deck" do
    game = games(:game2player)
    get game_url(game)
    assert_select "#common-resources .removed-terrain", count: 0

    game.update!(removed_terrain: "T")
    get game_url(game)
    assert_select "#common-resources .removed-terrain .side-card-label", text: "Scouts removed"
    assert_select "#common-resources .removed-terrain .player-card.card-T"
  end

  test "common resources lead with the Emperor's Decree and its rule text when one is drawn" do
    game = games(:game2player)
    get game_url(game)
    assert_select "#common-resources .decree-item", count: 0

    game.update!(decree: { "name" => "native_soil", "terrain" => "G" })
    get game_url(game)
    assert_select "#common-resources .decree-item .goal-name", text: /Emperor's Decree: Native Soil/
    assert_select "#common-resources .decree-item .goal-tooltip", text: /play that terrain/
  end

  test "select_action sets current_action type on the game" do
    game = games(:game2player)
    post select_action_game_url(game), params: { action_type: "paddock" }

    assert_response :redirect
    assert_equal "paddock", game.reload.current_action["type"]
  end

  test "POST action dispatches to select_settlement when paddock action has no from" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.current_action = { "type" => "paddock" }
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(5, 5, chris.order) }
    game.save
    chris.update!(tiles: [ { "klass" => "PaddockTile", "from" => "[2, 0]", "used" => false } ])

    post action_game_url(game), params: { build_row: 5, build_col: 5 }

    game.reload
    assert_equal "[5, 5]", game.current_action["from"], "select_settlement must have set from"
  end

  test "POST action dispatches to move_settlement when paddock action has from set" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(5, 5, chris.order) }
    game.current_action = { "type" => "paddock", "from" => "[5, 5]" }
    game.save
    chris.update!(tiles: [ { "klass" => "PaddockTile", "from" => "[2, 0]", "used" => false } ])
    dest = TurnEngine.new(game).buildable_cells.first
    raise "fixed board should offer a legal paddock destination" unless dest

    post action_game_url(game), params: { build_row: dest[0], build_col: dest[1] }

    game.reload
    assert game.board_contents.empty?(5, 5), "settlement must have moved"
    assert_equal chris.order, game.board_contents.player_at(*dest)
  end

  test "POST action dispatches to select_settlement when harbor action has no from" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 7, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.current_action = { "type" => "harbor" }
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(5, 5, chris.order) }
    game.save
    chris.update!(tiles: [ { "klass" => "HarborTile", "from" => "[2, 0]", "used" => false } ])

    post action_game_url(game), params: { build_row: 5, build_col: 5 }

    game.reload
    assert_equal "[5, 5]", game.current_action["from"], "select_settlement must have set from"
  end

  test "POST action dispatches to move_settlement when harbor action has from set" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 7, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(5, 5, chris.order) }
    game.current_action = { "type" => "harbor", "from" => "[5, 5]" }
    game.save
    chris.update!(tiles: [ { "klass" => "HarborTile", "from" => "[2, 0]", "used" => false } ])
    dest = TurnEngine.new(game).buildable_cells.first
    raise "fixed board should offer a legal harbor destination" unless dest

    post action_game_url(game), params: { build_row: dest[0], build_col: dest[1] }

    game.reload
    assert game.board_contents.empty?(5, 5), "settlement must have moved from origin"
    assert_equal chris.order, game.board_contents.player_at(*dest)
  end

  test "POST action dispatches to activate_tile_build when tower action" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 3, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(5, 5, chris.order) }
    game.current_action = { "type" => "tower" }
    game.save
    chris.update!(tiles: [ { "klass" => "TowerTile", "from" => "[3, 5]", "used" => false } ])

    post action_game_url(game), params: { build_row: 0, build_col: 0 }

    game.reload
    assert_equal chris.order, game.board_contents.player_at(0, 0), "tower tile must have built at border"
  end

  test "remove_meeple in a non-meeple phase degrades to no_content, not a 500" do
    game = games(:game2player)
    game.update!(current_action: { "type" => "mandatory" })

    post remove_meeple_game_url(game), params: { row: 5, col: 5 }

    assert_response :no_content
  end

  test "select_meeple in a non-meeple phase degrades to no_content, not a 500" do
    game = games(:game2player)
    game.update!(current_action: { "type" => "mandatory" })

    post select_meeple_game_url(game), params: { row: 5, col: 5 }

    assert_response :no_content
  end

  test "End turn button is absent for non-current player" do
    game = games(:game2player)
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    get game_url(game)

    assert_select "button", text: "End turn", count: 0
  end

  test "End turn button is absent when game is completed" do
    game = games(:game2player)
    game.update!(state: "completed")

    get game_url(game)

    assert_select "button", text: "End turn", count: 0
  end

  test "POST action does nothing when the requesting player is not the current player" do
    game = games(:game2player)
    game.boards = [ [ 4, 0 ], [ 5, 0 ], [ 0, 0 ], [ 1, 0 ] ]
    game.board_contents = BoardState.new
    game.mandatory_count = 3
    game.save
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    assert_no_difference -> { game.reload.move_count.to_i } do
      post action_game_url(game), params: { build_row: 3, build_col: 6 }
    end

    assert game.reload.board_contents.empty?(3, 6)
  end

  test "POST select_action does nothing when the requesting player is not the current player" do
    game = games(:game2player)
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    post select_action_game_url(game), params: { action_type: "paddock" }

    assert_equal "mandatory", game.reload.current_action["type"]
  end

  test "POST end_turn does nothing when the requesting player is not the current player" do
    game = games(:game2player)
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    post end_turn_game_url(game)

    assert_equal 0, game.reload.mandatory_count, "turn must not have advanced"
    assert_equal game_players(:chris).id, game.reload.current_player_id, "current player must not have changed"
  end

  test "POST undo_move does nothing when the requesting player is not the current player" do
    game = games(:game2player)
    # Give the game an undoable last move so undo would otherwise fire.
    game.moves.create!(
      order: (game.moves.maximum(:order) || 0) + 1,
      game_player: game_players(:chris),
      action: "build_settlement",
      deliberate: true,
      reversible: true,
      snapshot_before: game.capture_snapshot
    )
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    assert_no_difference -> { game.reload.moves.count } do
      post undo_move_game_url(game)
    end
  end

  test "POST end_turn does not call end_turn when paddock action is in progress" do
    game = games(:game2player)
    game.mandatory_count = 0
    game.current_action = { "type" => "paddock" }
    game.save

    post end_turn_game_url(game)

    assert_equal "paddock", game.reload.current_action["type"]
  end

  test "POST end_turn does not call end_turn when mandatory builds are incomplete" do
    game = games(:game2player)
    game.mandatory_count = 3
    game.save

    post end_turn_game_url(game)

    assert_equal 3, game.reload.mandatory_count
  end

  test "game show renders a button for an activatable PaddockTile" do
    game = games(:game2player)
    game.boards = [ [ 5, 0 ], [ 1, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    state = BoardState.new.tap { |s| s.place_settlement(0, 0, game.current_player.order) }
    game.board_contents = state
    game.save!
    chris = game_players(:chris)
    chris.tiles = [
      { "klass" => "MandatoryTile", "used" => false },
      { "klass" => "PaddockTile", "from" => "[2, 18]", "used" => false }
    ]
    chris.save

    get game_url(game)

    assert_select "form[action='#{select_action_game_path(game)}'] button", minimum: 1
  end

  test "game show does not render tile action buttons when it is not the viewer's turn" do
    game = games(:game2player)
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.mandatory_count = 0
    game.save
    paula = game_players(:paula)
    paula.tiles = [
      { "klass" => "MandatoryTile", "used" => false },
      { "klass" => "OasisTile", "from" => "[2, 7]", "used" => false }
    ]
    paula.save
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    get game_url(game)

    assert_select "form[action='#{select_action_game_path(game)}'] button", count: 0
  end

  test "game show does not render a button for a used PaddockTile" do
    game = games(:game2player)
    chris = game_players(:chris)
    chris.tiles = [
      { "klass" => "MandatoryTile", "used" => false },
      { "klass" => "PaddockTile", "from" => "[2, 18]", "used" => true }
    ]
    chris.save

    get game_url(game)

    assert_select "form[action='#{select_action_game_path(game)}'] button", count: 0
  end

  test "game show includes current-action span with data attributes" do
    game = games(:game2player)
    get game_url(game)
    assert_select "span#current-action[data-type='mandatory']"
  end

  test "game show renders each player's provisional rating badge" do
    game = games(:game2player)

    get game_url(game)

    assert_select ".rating-badge", text: "(1500?)", count: 2
  end

  test "game show renders rating deltas in the end game modal once rated" do
    game = games(:game2player)
    game.update!(
      state: "completed",
      scores: { "0" => { "total" => 10 }, "1" => { "total" => 5 } }
    )
    game_players(:chris).update!(rating_before: 1500, rating_after: 1510)
    game_players(:paula).update!(rating_before: 1500, rating_after: 1490)

    get game_url(game)

    assert_select "#end-game-modal .rating-row .score-value", text: /1500.*1510.*\+10/
    assert_select "#end-game-modal .rating-row .score-value", text: /1500.*1490.*-10/
  end

  test "game show renders treasure bonus scores in the end game modal" do
    game = games(:game2player)
    game.update!(
      state: "completed",
      scores: {
        "0" => { "castles" => { "score" => 1 }, "total" => 1 },
        "1" => { "castles" => { "score" => 1 }, "treasure" => { "score" => 3 }, "total" => 4 }
      }
    )

    get game_url(game)

    assert_select "#end-game-modal .score-table tbody tr td", text: "Treasure"
    assert_select "#end-game-modal .score-table .score-value", text: "3"
  end

  test "POST action dispatches to place_wall when quarry action" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 4, 0 ], [ 5, 0 ], [ 0, 0 ], [ 1, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(3, 5, chris.order) }
    game.current_action = { "type" => "quarry", "walls_placed" => 0 }
    game.save
    chris.update!(tiles: [ { "klass" => "QuarryTile", "from" => "[2, 0]", "used" => false } ])

    post action_game_url(game), params: { build_row: 3, build_col: 6 }

    assert_equal "Wall", game.reload.board_contents.tile_klass(3, 6), "quarry action must place a wall, not a settlement"
  end

  test "POST action auto-ends quarry action when no valid walls remain after first placement" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 4, 0 ], [ 5, 0 ], [ 0, 0 ], [ 1, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(3, 5, chris.order) }
    game.current_action = { "type" => "quarry", "walls_placed" => 0 }
    game.save
    chris.update!(tiles: [ { "klass" => "QuarryTile", "from" => "[2, 0]", "used" => false } ])

    post action_game_url(game), params: { build_row: 3, build_col: 6 }

    assert_equal "mandatory", game.reload.current_action["type"], "quarry action must auto-end when no valid placements remain"
  end

  test "GET new renders the new game form" do
    get new_game_url
    assert_response :success
  end

  test "GET new renders a speed select offering blitz and normal" do
    get new_game_url
    assert_select "select[name=?]", "game[speed]" do
      assert_select "option[value=blitz]"
      assert_select "option[value=normal]"
    end
  end

  test "GET new renders expansion options with all expansions enabled" do
    get new_game_url
    assert_select "input[name='game[options][expansions][]'][value=nomads][checked]:not([disabled])"
    assert_select "input[name='game[options][expansions][]'][value=crossroads][checked]:not([disabled])"
    assert_select "input[name='game[options][expansions][]'][value=marshlands][checked]:not([disabled])"
    assert_select "input[name='game[options][expansions][]'][value=harvest][checked]:not([disabled])"
    assert_select "select#game_options_decree[name='game[options][decree]']"
    options = css_select("select#game_options_decree option")
    assert_equal [ "None", "" ], [ options.first.text, options.first["value"] ]
    assert_equal [ [ "Sometimes (50%)", "sometimes" ], [ "Usually (80%)", "usually" ], [ "Random", "random" ] ],
      options[1..3].map { |o| [ o.text, o["value"] ] }
    assert_select "select#game_options_decree option[selected]", count: 1, text: "Sometimes (50%)"
    assert_equal Game::DECREES.values.map { |d| d[:label] }.sort, options.drop(4).map(&:text), "decrees alphabetically"
    assert_select "input#game_options_nomads_sword[checked]"
  end

  test "POST create stores chosen options and ignores disabled expansions" do
    post games_url, params: { game: { options: { expansions: %w[nomads bogus], nomads_sword: "0" } } }
    assert_equal({ "expansions" => %w[nomads], "nomads_sword" => false }, Game.last.options)
  end

  test "POST create without nomads omits sword option" do
    post games_url, params: { game: { options: { expansions: %w[crossroads], nomads_sword: "1" } } }
    assert_equal({ "expansions" => %w[crossroads] }, Game.last.options)
  end

  test "POST create stores the chosen decree in the game's options, and ignores unknown or empty ones" do
    post games_url, params: { game: { options: { decree: "ferry" } } }
    assert_equal "ferry", Game.last.options["decree"]

    %w[random sometimes usually].each do |choice|
      post games_url, params: { game: { options: { decree: choice } } }
      assert_equal choice, Game.last.options["decree"]
    end

    post games_url, params: { game: { options: { decree: "bogus" } } }
    assert_nil Game.last.options["decree"]

    post games_url, params: { game: { options: { decree: "" } } }
    assert_nil Game.last.options["decree"]
  end

  test "a game started with a chosen decree puts that decree in play, every time" do
    Game::DECREES.each_key do |name|
      game = Game.new(state: "waiting", options: { "decree" => name })
      game.add_player(users(:chris))
      game.add_player(users(:jules))
      game.save!
      game.start
      assert_equal name, game.decree["name"]
    end
  end

  test "a Random decree is resolved to one of the decrees when the game starts" do
    game = Game.new(state: "waiting", options: { "decree" => "random" })
    game.add_player(users(:chris))
    game.add_player(users(:jules))
    game.save!
    game.start
    assert_includes Game::DECREES.keys, game.decree["name"]
    assert_equal "Decree: #{Game::DECREES[game.decree["name"]][:label]}", game.moves.find_by!(action: "select_decree").message
    assert_equal "random", game.options["decree"]
  end

  # Starts a game whose percentile roll (rand(100)) is fixed.
  def start_with_decree_roll(choice, roll)
    game = Game.new(state: "waiting", options: { "decree" => choice })
    game.define_singleton_method(:rand) { |max = 0| max == 100 ? roll : super(max) }
    game.add_player(users(:chris))
    game.add_player(users(:jules))
    game.save!
    game.start
    game
  end

  test "Sometimes puts a decree in play in 50% of games, Usually in 80%" do
    { "sometimes" => 50, "usually" => 80 }.each do |choice, percent|
      game = start_with_decree_roll(choice, percent - 1)
      assert_includes Game::DECREES.keys, game.decree["name"], choice
      assert_equal choice, game.options["decree"]

      game = start_with_decree_roll(choice, percent)
      assert_nil game.decree, choice
      assert_equal "Decree: None", game.moves.find_by!(action: "select_decree").message, choice
    end
  end

  test "a game with Emperor's Choice None logs no decree entry" do
    game = start_with_decree_roll("", 0)
    assert_not game.moves.exists?(action: "select_decree")
  end

  test "POST create logs the expansions and Emperor's Choice in the game_options move message" do
    post games_url, params: { game: { options: { expansions: %w[nomads harvest], nomads_sword: "0", decree: "usually" } } }
    assert_equal "Game options: Untimed · Expansions: Nomads (No Sword), Harvest · Decree: Usually (80%)",
      Game.last.moves.find_by!(action: "game_options").message
  end

  test "GET new renders a help dialog explaining timed games" do
    get new_game_url
    assert_select "dialog"
  end

  test "POST create creates a game and redirects to dashboard" do
    assert_difference("Game.count", 1) do
      post games_url
    end
    assert_redirected_to dashboard_path
  end

  test "POST create logs the table opening and game options as deliberate, irreversible moves" do
    post games_url
    game = Game.last

    opened = game.moves.find_by(action: "open_table")
    assert_equal "Chris opened the table", opened.message
    assert_equal game.game_players.find_by(player: users(:chris)), opened.game_player
    assert opened.deliberate
    assert_not opened.reversible

    options = game.moves.find_by(action: "game_options")
    assert_equal "Game options: Untimed · Expansions: None · Decree: None", options.message
    assert_nil options.game_player_id
    assert options.deliberate
    assert_not options.reversible
  end

  test "POST create with a speed param sets the game's speed" do
    post games_url, params: { game: { speed: "blitz" } }
    assert_equal "blitz", Game.last.speed
  end

  test "POST create without a speed param leaves the game untimed" do
    post games_url
    assert_nil Game.last.speed
  end

  test "POST create logs the chosen speed in the game_options move message" do
    post games_url, params: { game: { speed: "blitz" } }
    options = Game.last.moves.find_by(action: "game_options")
    assert_includes options.message, "Blitz"
  end

  test "POST create rejects a speed that is not a recognized option" do
    assert_no_difference("Game.count") do
      post games_url, params: { game: { speed: "warp" } }
    end
    assert_response :unprocessable_content
  end

  test "POST action with mandatory current_action dispatches build_settlement" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new
    game.current_action = { "type" => "mandatory" }
    game.mandatory_count = Game::MANDATORY_COUNT
    game.save
    chris.update!(hand: [ "G" ])
    target = TurnEngine.new(game).buildable_cells.first
    raise "fixed board should offer a legal mandatory build" unless target

    post action_game_url(game), params: { build_row: target[0], build_col: target[1] }

    assert_equal chris.order, game.reload.board_contents.player_at(*target)
  end

  test "POST action with oasis current_action dispatches activate_tile_build" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(0, 2, chris.order) }
    game.current_action = { "type" => "oasis" }
    game.save
    chris.tiles = [ { "klass" => "OasisTile", "from" => "[2, 7]", "used" => false } ]
    chris.save

    post action_game_url(game), params: { build_row: 0, build_col: 1 }

    assert_equal chris.order, game.reload.board_contents.player_at(0, 1)
  end

  test "POST action with donation tile current_action dispatches activate_tile_build" do
    game = games(:game2player)
    chris = game_players(:chris)
    # OasisBoard has Desert at [0,0]; place settlement elsewhere so fallback path is used
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(5, 5, chris.order) }
    game.current_action = { "type" => "donationdesert", "klass" => "DonationDesertTile", "remaining" => 3 }
    game.save
    chris.tiles = [ { "klass" => "DonationDesertTile", "from" => "[0, 5]", "used" => false } ]
    chris.save

    post action_game_url(game), params: { build_row: 0, build_col: 0 }

    assert_equal chris.order, game.reload.board_contents.player_at(0, 0)
  end

  test "GET show answers a Turbo form's redirect (turbo-stream Accept) with the HTML page, not a stream" do
    get game_url(games(:game2player)), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" }

    assert_response :success
    assert_equal "text/html", response.media_type
    assert_select "#game-area"
  end

  test "POST join adds the current user to the game" do
    game = Game.create!(state: "waiting")
    game.add_player(users(:chris))

    post session_url, params: { email_address: "paula@example.com", password: "password" }
    post join_game_url(game)

    assert_includes game.reload.players, users(:paula)
  end

  test "POST join redirects to the game" do
    game = Game.create!(state: "waiting")
    game.add_player(users(:chris))

    post session_url, params: { email_address: "paula@example.com", password: "password" }
    post join_game_url(game)

    assert_redirected_to game_path(game)
  end

  test "POST join logs the joining player as a deliberate, irreversible move" do
    game = Game.create!(state: "waiting")
    game.add_player(users(:chris))

    post session_url, params: { email_address: "paula@example.com", password: "password" }
    post join_game_url(game)

    joined = game.reload.moves.find_by(action: "join_table")
    assert_equal "Paula joined the table", joined.message
    assert_equal game.game_players.find_by(player: users(:paula)), joined.game_player
    assert joined.deliberate
    assert_not joined.reversible
  end

  test "POST join refreshes both players' Next Game, since the game starts on one of their turns" do
    game = Game.create!(state: "waiting")
    game.add_player(users(:chris))

    post session_url, params: { email_address: "paula@example.com", password: "password" }
    post join_game_url(game)

    [ users(:chris), users(:paula) ].each do |user|
      sent = capture_turbo_stream_broadcasts("user_#{user.id}_next_game")
      assert_equal [ [ "update", "next-game" ] ], sent.map { |e| [ e["action"], e["target"] ] }, user.handle
    end
  end

  test "POST join starts a timed game without stamping anyone's clock_started_at" do
    game = Game.create!(state: "waiting", speed: "blitz")
    game.add_player(users(:chris))

    post session_url, params: { email_address: "paula@example.com", password: "password" }
    post join_game_url(game)

    assert game.reload.playing?
    game.game_players.each { |gp| assert_nil gp.clock_started_at }
  end

  test "POST undo_move redirects to the game" do
    game = games(:game2player)
    post undo_move_game_url(game)
    assert_redirected_to game_path(game)
  end

  test "POST undo_move logs a tagged game action timing" do
    game = games(:game2player)
    log = StringIO.new
    original_logger = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(log)

    post undo_move_game_url(game)

    assert_match(/\[PERF-game\] game_id=#{game.id} action=undo_move stage=request/, log.string)
  ensure
    Rails.logger = original_logger
  end

  test "POST action does nothing when game is completed" do
    game = games(:game2player)
    game.update!(state: "completed")
    move_count_before = game.moves.count

    post action_game_url(game), params: { build_row: 0, build_col: 0 }, as: :turbo_stream

    assert_equal move_count_before, game.moves.count
  end

  test "POST select_action does nothing when game is completed" do
    game = games(:game2player)
    game.update!(state: "completed")
    action_before = game.current_action

    post select_action_game_url(game), params: { action_type: "oasis" }, as: :turbo_stream

    assert_equal action_before, game.reload.current_action
  end

  test "POST end_turn does nothing when game is completed" do
    game = games(:game2player)
    game.update!(state: "completed", mandatory_count: 0)
    move_count_before = game.moves.count

    post end_turn_game_url(game), as: :turbo_stream

    assert_equal move_count_before, game.moves.count
  end

  test "POST undo_move does nothing when game is completed" do
    game = games(:game2player)
    game.update!(state: "completed")
    move_count_before = game.moves.count

    post undo_move_game_url(game), as: :turbo_stream

    assert_equal move_count_before, game.moves.count
  end

  test "undo_move broadcasts the undo play_sound turbo stream" do
    game = games(:game2player)
    broadcasts = capture_turbo_stream_broadcasts("game_#{game.id}") do
      post undo_move_game_url(game)
    end
    assert broadcasts.any? { |b| b.to_s.include?(%(action="play_sound")) && b.to_s.include?(%(key="undo")) },
      "expected a play_sound[key=undo] broadcast, got: #{broadcasts.inspect}"
  end

  test "POST create broadcasts dashboard update to non-participating users" do
    paula = users(:paula)

    assert_turbo_stream_broadcasts("user_#{paula.id}") do
      post games_url
    end
  end

  test "join broadcasts dashboard update to the joining user" do
    chris = users(:chris)

    assert_turbo_stream_broadcasts("user_#{chris.id}") do
      post join_game_url(games(:waiting_game))
    end
  end

  test "join takes the table off everyone else's dashboard" do
    bystander = User.create!(email_address: "by@example.com", handle: "bystander", password: "password", approved: true)

    post join_game_url(games(:waiting_game))

    assert_includes capture_turbo_stream_broadcasts("user_#{bystander.id}").map { |e| e["target"] }, "dashboard-waiting-games"
  end

  # A waiting table shows the table page, not the game, so nobody is subscribed to the game yet:
  # the opener is redirected (broadcast_redirect) and the joiner follows the response.
  test "join renders nothing for the game's own stream" do
    game = games(:waiting_game)

    assert_no_turbo_stream_broadcasts("game_#{game.id}") do
      post join_game_url(game)
    end
  end

  test "build broadcasts board, turn-state, common-resources, a log entry, and private updates" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new
    game.current_action = { "type" => "mandatory" }
    game.mandatory_count = Game::MANDATORY_COUNT
    game.save
    chris.update!(hand: [ "G" ])
    target = TurnEngine.new(game).buildable_cells.first
    raise "fixed board should offer a legal mandatory build" unless target

    post action_game_url(game), params: { build_row: target[0], build_col: target[1] }

    public_broadcasts = capture_turbo_stream_broadcasts("game_#{game.id}")
    targets = public_broadcasts.map { |e| e["target"] }
    assert_includes targets, "board"
    assert_includes targets, "turn-state"
    assert_includes targets, "common-resources"

    log_entry = public_broadcasts.find { |e| e["target"] == "log" }
    assert_match "built a settlement", log_entry.text

    private_targets = capture_turbo_stream_broadcasts("game_player_#{chris.id}_private").map { |e| e["target"] }
    assert_includes private_targets, "game_player_#{chris.id}"
    assert_includes private_targets, "end-turn-area"
  end

  test "activating a tile broadcasts the tile as used and logs the build" do
    game = games(:game2player)
    chris = game_players(:chris)
    game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    game.board_contents = BoardState.new.tap { |s| s.place_settlement(0, 2, chris.order) }
    game.current_action = { "type" => "oasis" }
    game.save
    chris.tiles = [ { "klass" => "OasisTile", "from" => "[2, 7]", "used" => false } ]
    chris.save

    post action_game_url(game), params: { build_row: 0, build_col: 1 }

    own_panel = capture_turbo_stream_broadcasts("game_player_#{chris.id}_private")
      .find { |e| e["target"] == "game_player_#{chris.id}" }
    assert_not_empty own_panel.css(".player-tile.tile-used .tile-container.oasis"),
      "expected the Oasis tile to render as used"

    log_entry = capture_turbo_stream_broadcasts("game_#{game.id}").find { |e| e["target"] == "log" }
    assert_match "built a settlement", log_entry.text
  end

  test "end_turn broadcasts turn-state, a log entry, and private end-turn-area updates" do
    game = games(:game2player)
    paula = game_players(:paula)
    game.mandatory_count = 0
    game.save

    post end_turn_game_url(game)

    public_broadcasts = capture_turbo_stream_broadcasts("game_#{game.id}")
    assert_includes public_broadcasts.map { |e| e["target"] }, "turn-state"

    log_entry = public_broadcasts.find { |e| e["target"] == "log" }
    assert_match "ended their turn", log_entry.text

    private_targets = capture_turbo_stream_broadcasts("game_player_#{paula.id}_private").map { |e| e["target"] }
    assert_includes private_targets, "end-turn-area"
  end

  test "the final end_turn that completes the game broadcasts the end-game modal" do
    game = games(:game2player)
    paula = game_players(:paula)
    game.update!(current_player: paula, mandatory_count: 0, end_trigger_count: 1)
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    post end_turn_game_url(game)

    modal = capture_turbo_stream_broadcasts("game_#{game.id}").find { |e| e["target"] == "game-area" }
    assert_not_nil modal, "expected an end-game modal broadcast"
    assert_equal "append", modal["action"]
    assert_equal "completed", game.reload.state
  end

  test "no player-spinner or active tile shows for the player who would have gone next once the game completes" do
    game = games(:game2player)
    chris = game_players(:chris)
    paula = game_players(:paula)
    chris.tiles = [ { "klass" => "MandatoryTile", "used" => false } ]
    chris.save!
    game.update!(current_player: paula, mandatory_count: 0, end_trigger_count: 1)
    post session_url, params: { email_address: "paula@example.com", password: "password" }

    post end_turn_game_url(game)
    assert_equal "completed", game.reload.state
    assert_nil game.current_player_id

    post session_url, params: { email_address: "chris@example.com", password: "password" }
    get game_url(game)

    assert_select ".player-spinner", count: 0
    assert_select ".player-tile.tile-active", count: 0
  end

  test "POST resign ends the game, logs the resignation, and stays on the game page" do
    game = games(:game2player)
    post resign_game_url(game)
    assert_redirected_to game_path(game)
    assert_not_nil game_players(:chris).reload.resigned_at
    assert_equal "completed", game.reload.state
    assert game.moves.exists?(action: "resign")
  end

  test "POST resign does nothing when user is not a player in the game" do
    game = games(:paula_jules_game)
    post resign_game_url(game)
    assert_redirected_to game_path(game)
    assert_equal "playing", game.reload.state
    assert_nil game_players(:paula_in_paula_jules_game).reload.resigned_at
  end

  test "POST claim_victory resigns the flagged current player and completes the game" do
    game = new_timed_game(speed: "blitz")
    current = game.current_player
    opponent = game.game_players.find { |gp| gp != current }
    current.update!(clock_started_at: Time.current, time_remaining_ms: 1_000)
    post session_url, params: { email_address: opponent.player.email_address, password: "password" }

    travel 2.seconds do
      post claim_victory_game_url(game)
    end

    assert_redirected_to game_path(game)
    assert current.reload.resigned?
    assert_equal "completed", game.reload.state
    assert_equal opponent, game.moves.find_by!(action: "resign").game_player, "logged in the claimant's color"
  end

  test "POST claim_victory does nothing when the current player is not flagged" do
    game = new_timed_game(speed: "blitz")
    current = game.current_player
    opponent = game.game_players.find { |gp| gp != current }
    current.update!(clock_started_at: Time.current, time_remaining_ms: 100_000)
    post session_url, params: { email_address: opponent.player.email_address, password: "password" }

    post claim_victory_game_url(game)

    assert_redirected_to game_path(game)
    assert_not current.reload.resigned?
    assert_equal "playing", game.reload.state
  end

  test "POST claim_victory does nothing when the requester is not an opponent" do
    game = new_timed_game(speed: "blitz")
    current = game.current_player
    current.update!(clock_started_at: Time.current, time_remaining_ms: 1_000)
    post session_url, params: { email_address: current.player.email_address, password: "password" }

    travel 2.seconds do
      post claim_victory_game_url(game)
    end

    assert_not current.reload.resigned?
    assert_equal "playing", game.reload.state
  end

  test "POST claim_victory does nothing for an untimed game" do
    game = games(:game2player)
    paula = game_players(:paula)
    post session_url, params: { email_address: paula.player.email_address, password: "password" }

    post claim_victory_game_url(game)

    assert_not game_players(:chris).reload.resigned?
    assert_equal "playing", game.reload.state
  end

  test "POST claim_victory does nothing once the game is already completed" do
    game = new_timed_game(speed: "blitz")
    current = game.current_player
    opponent = game.game_players.find { |gp| gp != current }
    current.update!(clock_started_at: Time.current, time_remaining_ms: 1_000)
    post session_url, params: { email_address: opponent.player.email_address, password: "password" }
    travel(2.seconds) { post claim_victory_game_url(game) }
    assert_equal "completed", game.reload.state

    post claim_victory_game_url(game)

    assert_response :redirect
    assert_equal "completed", game.reload.state
  end

  test "Claim victory button is visible for an opponent once the current player is flagged" do
    game = new_timed_game(speed: "blitz")
    current = game.current_player
    opponent = game.game_players.find { |gp| gp != current }
    current.update!(clock_started_at: Time.current, time_remaining_ms: 1_000)
    post session_url, params: { email_address: opponent.player.email_address, password: "password" }

    travel 2.seconds do
      get game_url(game)
    end

    assert_select "[data-controller='claim-victory']:not([hidden]) form[action=?]", claim_victory_game_path(game)
  end

  test "Claim victory button renders hidden for an opponent while the current player is not flagged" do
    game = new_timed_game(speed: "blitz")
    current = game.current_player
    opponent = game.game_players.find { |gp| gp != current }
    current.update!(clock_started_at: Time.current, time_remaining_ms: 100_000)
    post session_url, params: { email_address: opponent.player.email_address, password: "password" }

    get game_url(game)

    # Present but hidden: clock_controller reveals it live the instant the
    # clock flags, so no reload/broadcast is needed to surface the button.
    assert_select "[data-controller='claim-victory'][hidden] form[action=?]", claim_victory_game_path(game)
  end

  test "Claim victory button is absent for the flagged player themselves" do
    game = new_timed_game(speed: "blitz")
    current = game.current_player
    current.update!(clock_started_at: Time.current, time_remaining_ms: 1_000)
    post session_url, params: { email_address: current.player.email_address, password: "password" }

    travel 2.seconds do
      get game_url(game)
    end

    assert_select "form[action=?]", claim_victory_game_path(game), count: 0
  end

  test "per-player clocks render for a timed game" do
    game = new_timed_game(speed: "blitz")
    post session_url, params: { email_address: game.current_player.player.email_address, password: "password" }

    get game_url(game)

    assert_select ".player-clock", 2
  end

  test "no clocks render for an untimed game" do
    game = games(:game2player)

    get game_url(game)

    assert_select ".player-clock", 0
  end

  test "POST undo_max_moves does nothing when the requesting player is not the current player" do
    game = games(:game2player)
    chris = game_players(:chris)
    snapshot = game.capture_snapshot

    game.moves.create!(
      order: (game.moves.maximum(:order) || 0) + 1,
      game_player: chris,
      action: "open_table",
      deliberate: true,
      reversible: false,
      snapshot_before: snapshot
    )

    game.moves.create!(
      order: (game.moves.maximum(:order) || 0) + 1,
      game_player: chris,
      action: "build_settlement",
      deliberate: true,
      reversible: true,
      snapshot_before: snapshot
    )

    post session_url, params: { email_address: "paula@example.com", password: "password" }

    assert_no_difference -> { game.reload.moves.count } do
      post undo_max_moves_game_url(game)
    end
  end

  test "POST undo_max_moves undoes all reversible moves until reaching a non-reversible move" do
    game = games(:game2player)
    chris = game_players(:chris)
    snapshot = game.capture_snapshot

    # Add an irreversible move
    game.moves.create!(
      order: (game.moves.maximum(:order) || 0) + 1,
      game_player: chris,
      action: "open_table",
      deliberate: true,
      reversible: false,
      snapshot_before: snapshot
    )

    # Add several reversible moves after the irreversible one
    3.times do |i|
      game.moves.create!(
        order: (game.moves.maximum(:order) || 0) + 1,
        game_player: chris,
        action: "build_settlement",
        deliberate: true,
        reversible: true,
        snapshot_before: snapshot
      )
    end

    initial_move_count = game.moves.count
    post undo_max_moves_game_url(game)
    final_move_count = game.reload.moves.count

    assert_equal 3, initial_move_count - final_move_count, "expected 3 reversible moves to be undone"
  end

  def new_timed_game(speed:)
    game = Game.create!(state: "waiting", speed: speed)
    game.add_player(users(:chris))
    game.add_player(users(:paula))
    game.start
    game.reload
  end

  test "opener can cancel a waiting table" do
    game = games(:chris_waiting_game)

    assert_difference -> { Game.count }, -1 do
      post cancel_game_url(game)
    end
    assert_redirected_to dashboard_path
  end

  test "non-opener cannot cancel a waiting table" do
    assert_no_difference -> { Game.count } do
      post cancel_game_url(games(:waiting_game))
    end
  end

  test "playing game cannot be canceled" do
    assert_no_difference -> { Game.count } do
      post cancel_game_url(games(:game2player))
    end
  end

  test "my games shows a cancel button only on my waiting tables" do
    get dashboard_url
    assert_select "form[action=?]", cancel_game_path(games(:chris_waiting_game))
    assert_select "form[action=?]", cancel_game_path(games(:game2player)), count: 0
  end

  # --- real time, invites ---

  def presence_for(user, kind, id = kind)
    Presence.create!(user: user, kind: kind, connection_id: "#{id}-#{user.id}", last_ping_at: Time.current)
  end

  test "Real Time option is enabled below the table limit" do
    get new_game_url

    assert_select "option[value=realtime]"
    assert_select "option[value=realtime][disabled]", count: 0
  end

  test "Real Time option is disabled at the table limit" do
    3.times { post games_url, params: { game: { speed: "realtime" } } }

    get new_game_url

    assert_select "option[value=realtime][disabled]"
  end

  test "a fourth unstarted Real Time table is refused" do
    3.times { post games_url, params: { game: { speed: "realtime" } } }

    assert_no_difference "Game.count" do
      post games_url, params: { game: { speed: "realtime" } }
    end
    assert_response :unprocessable_content
  end

  test "creating a Real Time table sets realtime and no clock" do
    post games_url, params: { game: { speed: "realtime" } }

    game = Game.order(:id).last
    assert game.realtime?
    assert_nil game.speed
  end

  test "creating a table can reserve the spot for an approved player" do
    post games_url, params: { game: { speed: "", invited_user_id: users(:paula).id } }
    assert_equal users(:paula).id, Game.order(:id).last.invited_user_id
  end

  test "inviting yourself is ignored" do
    post games_url, params: { game: { speed: "", invited_user_id: users(:chris).id } }
    assert_nil Game.order(:id).last.invited_user_id
  end

  test "cannot open a real-time table while in a playing real-time game" do
    busy = Game.create!(state: "playing", realtime: true)
    busy.add_player(users(:chris))
    busy.add_player(users(:jules))

    assert_no_difference -> { Game.count } do
      post games_url, params: { game: { speed: "realtime" } }
    end
    assert_response :unprocessable_content
  end

  test "join is rejected for a table reserved for someone else" do
    game = Game.create!(state: "waiting", invited_user: users(:jules))
    game.add_player(users(:paula))

    post join_game_url(game)

    assert_redirected_to dashboard_path
    assert_not_includes game.reload.players, users(:chris)
  end

  test "reserved table can be joined by the invitee" do
    game = Game.create!(state: "waiting", invited_user: users(:chris))
    game.add_player(users(:paula))

    post join_game_url(game)

    assert_redirected_to game_path(game)
    assert game.reload.playing?
  end

  test "real-time join is rejected when the opener is off the dashboard" do
    game = Game.create!(state: "waiting", realtime: true)
    game.add_player(users(:paula))

    post join_game_url(game)

    assert_redirected_to dashboard_path
    assert game.reload.waiting?
  end

  test "real-time join works with the opener on the dashboard and redirects the opener" do
    game = Game.create!(state: "waiting", realtime: true)
    game.add_player(users(:paula))
    presence_for(users(:paula), "dashboard")

    broadcasts = capture_turbo_stream_broadcasts("user_#{users(:paula).id}") do
      post join_game_url(game)
    end

    assert_redirected_to game_path(game)
    assert broadcasts.any? { |b| b.to_s.include?(%(action="redirect")) && b.to_s.include?(game_path(game)) },
      "expected a redirect stream to the opener"
  end

  test "you cannot join a table you opened" do
    game = games(:chris_waiting_game)
    post join_game_url(game)
    assert_redirected_to dashboard_path
    assert game.reload.waiting?
  end

  test "dashboard lists real-time tables whose opener is on the dashboard" do
    game = Game.create!(state: "waiting", realtime: true)
    game.add_player(users(:paula))

    get dashboard_url
    assert_select "#dashboard-realtime-games form[action=?]", join_game_path(game), count: 0

    presence_for(users(:paula), "dashboard")
    get dashboard_url
    assert_select "#dashboard-realtime-games form[action=?]", join_game_path(game)
    assert_select "#dashboard-waiting-games form[action=?]", join_game_path(game), count: 0
  end

  test "dashboard shows online dots next to handles" do
    presence_for(users(:paula), "site")
    get dashboard_url
    assert_select "#dashboard-waiting-games .presence-#{users(:paula).id}.online"
  end

  test "invited table shows an invitation label to the invitee only" do
    game = Game.create!(state: "waiting", invited_user: users(:chris))
    game.add_player(users(:paula))

    get dashboard_url
    assert_select "#dashboard-waiting-games .invite-badge", text: /Invitation from Paula/
  end

  test "inviting someone who opted out creates no table and says why" do
    users(:paula).update!(preferences: { "allow_invites" => false })
    assert_no_difference "Game.count" do
      post games_url, params: { game: { speed: "", invited_user_id: users(:paula).id } }
    end
    assert_response :unprocessable_content
    assert_match "Paula isn&#39;t accepting invitations", response.body
    get new_game_url
    assert_select "#game_invited_user_id option[value=?]", users(:paula).id.to_s, count: 0
  end

  def paula_opens(**attrs)
    Game.create!(state: "waiting", **attrs).tap { |g| g.players << users(:paula) }
  end

  test "invitee sees the invitation with Join and Decline" do
    game = paula_opens(invited_user: users(:chris))
    get game_url(game)
    assert_response :success
    assert_select "form[action=?]", join_game_path(game)
    assert_select "form[action=?]", decline_game_path(game)
    assert_match "Paula", response.body
    assert_match "Expansions:", response.body
  end

  test "open tables on the dashboard link to their preview page" do
    presence_for(users(:paula), "dashboard")
    tables = { "waiting" => paula_opens, "realtime" => paula_opens(realtime: true) }
    get dashboard_url
    tables.each { |list, game| assert_select "#dashboard-#{list}-games a[href=?]", game_path(game) }
  end

  test "owner sees Cancel table, not Join" do
    game = games(:chris_waiting_game)
    get game_url(game)
    assert_select "form[action=?]", cancel_game_path(game)
    assert_select "form[action=?]", join_game_path(game), count: 0
  end

  test "a Real Time owner on their table page still counts as available" do
    game = Game.create!(state: "waiting", realtime: true)
    game.players << users(:chris)
    get game_url(game)
    assert_select "[data-controller=presence][data-presence-kind-value=dashboard]"
  end

  test "reserved or missing tables go to the dashboard" do
    [ paula_opens(invited_user: users(:jules)).id, 0 ].each do |id|
      get game_url(id)
      assert_redirected_to dashboard_path
      assert_equal "That table is no longer available", flash[:alert]
    end
  end

  test "unjoinable real-time table explains and offers no Join" do
    game = paula_opens(realtime: true)
    get game_url(game)
    assert_select "form[action=?]", join_game_path(game), count: 0
    assert_match "Paula isn&#39;t available right now", response.body
  end

  test "only the invitee can decline, and declining removes the table" do
    open_table = paula_opens
    assert_no_difference("Game.count") { post decline_game_url(open_table) }
    invite = paula_opens(invited_user: users(:chris))
    assert_difference("Game.count", -1) { post decline_game_url(invite) }
    assert_redirected_to dashboard_path
    post decline_game_url(invite)
    assert_equal "That table is no longer available", flash[:alert]
    post join_game_url(invite)
    assert_equal "That table is no longer available", flash[:alert]
  end

  test "My Games links an unstarted table to its page" do
    get dashboard_url
    assert_select "a[href=?]", game_path(games(:chris_waiting_game))
  end

  test "rematch pre-fills opponent and options and creates nothing" do
    game = games(:game2player)
    game.update!(speed: "blitz", options: { "expansions" => [ "harvest" ] })
    assert_no_difference("Game.count") { get new_game_url(rematch: game.id) }
    assert_select "#game_invited_user_id option[selected][value=?]", users(:paula).id.to_s
    assert_select "select#game_speed option[selected][value=blitz]"
    assert_select "#game_options_expansions_harvest[checked]"
    assert_select "#game_options_expansions_nomads[checked]", count: 0
    assert_select "select#game_options_decree option[selected][value='']"
  end

  test "rematch of someone else's game is an ordinary new game" do
    get new_game_url(rematch: games(:paula_jules_game).id)
    assert_response :success
    assert_select "#game_invited_user_id option[selected][value=?]", users(:paula).id.to_s, count: 0
  end

  test "rematch says when the opponent no longer takes invites" do
    users(:paula).update!(preferences: { "allow_invites" => false })
    get new_game_url(rematch: games(:game2player).id)
    assert_match "Paula isn&#39;t accepting invitations", response.body
  end

  test "creating an invitation and declining one send their emails" do
    users(:paula).update!(preferences: { "email_events" => %w[invited declined] })
    assert_enqueued_emails(1) { post games_url, params: { game: { speed: "", invited_user_id: users(:paula).id } } }
    invite = paula_opens(invited_user: users(:chris))
    assert_enqueued_emails(1) { post decline_game_url(invite) }
  end

  test "canceling a table that is already gone says so" do
    post cancel_game_url(0)
    assert_redirected_to dashboard_path
    assert_equal "That table is no longer available", flash[:alert]
  end

  # --- Plain-HTML responses and guard paths ---

  test "undo_move and undo_max_moves undo the current player's reversible move" do
    game = games(:game2player)
    add_undoable_move = lambda do
      game.moves.create!(
        order: (game.moves.maximum(:order) || 0) + 1,
        game_player: game_players(:chris), action: "build_settlement",
        deliberate: true, reversible: true, snapshot_before: game.capture_snapshot
      )
    end

    add_undoable_move.call
    assert_difference -> { game.reload.moves.count }, -1 do
      post undo_move_game_url(game)
    end

    add_undoable_move.call
    assert_difference -> { game.reload.moves.count }, -1 do
      post undo_max_moves_game_url(game)
    end
  end

  test "undo actions with nothing to undo still redirect for html" do
    game = games(:game2player)

    post undo_move_game_url(game)
    assert_redirected_to game_url(game)
    post undo_max_moves_game_url(game)
    assert_redirected_to game_url(game)
  end

  test "end_tile_action redirects for html" do
    game = games(:game2player)

    post end_tile_action_game_url(game)
    assert_redirected_to game_url(game)
  end

  test "tile activation endpoints answer html requests with no content" do
    game = games(:game2player)

    [
      confirm_canoe_game_url(game),
      skip_canoe_game_url(game),
      activate_tile_game_url(game, tile: "OutpostTile"),
      activate_tile_game_url(game, tile: "FortTile"),
      activate_tile_game_url(game, tile: "CathedralTile", mode: "build"),
      activate_tile_game_url(game, tile: "BazaarTile", copy: "FarmTile"),
      activate_tile_game_url(game, tile: "SpyNetworkTile", copy: "FarmTile")
    ].each do |url|
      post url
      assert_response :no_content, url
    end
  end

  test "a table reserved for someone else is gone for everyone else" do
    game = games(:chris_waiting_game)
    game.update!(invited_user: users(:jules))
    delete session_url
    post session_url, params: { email_address: users(:paula).email_address, password: "password" }

    get game_url(game)

    assert_redirected_to dashboard_path
  end

  test "rematch of a realtime game pre-fills the realtime speed" do
    game = games(:game2player)
    game.update!(realtime: true)

    get new_game_url(rematch: game.id)

    assert_select "select#game_speed option[selected][value=realtime]"
  end

  test "waiting on another player offers Next Game, a GET to the game where it is my turn" do
    get game_url(games(:paula_turn_game))

    assert_select "#next-game" do
      assert_select "form[method=get][action=?]", game_path(games(:game2player)) do
        assert_select "button", text: "Next Game"
      end
    end
  end

  test "a player's game page listens for their Next Game updates" do
    get game_url(games(:paula_turn_game))

    stream = Turbo::StreamsChannel.signed_stream_name("user_#{users(:chris).id}_next_game")
    assert_select "turbo-cable-stream-source[signed-stream-name=?]", stream
  end

  test "on my own turn there is no Next Game" do
    get game_url(games(:game2player))

    assert_select "#next-game", count: 0
  end
end

class GamesControllerUnauthenticatedTest < ActionDispatch::IntegrationTest
  test "GET show redirects to login when not authenticated" do
    get game_url(games(:game2player))
    assert_redirected_to new_session_path
  end

  test "POST action redirects to login when not authenticated" do
    post action_game_url(games(:game2player)), params: { build_row: 0, build_col: 0 }
    assert_redirected_to new_session_path
  end
end

