require "test_helper"

# TurnEngine#place_piece / #remove_piece / #move_piece: the one way a Sub-phase changes the board.
# Each logs the move, updates supply and runs the Aftermath (see CONTEXT.md).
class BoardMutationTest < ActiveSupport::TestCase
  def engine_for(scenario)
    game = scenario.game.reload
    game.instantiate
    game.link_current_player!
    TurnEngine.new(game)
  end

  def player(scenario, order) = scenario.game.game_players.find { |gp| gp.order == order }

  test "a City Hall takes its whole cluster, logs one move and claims each row's Mayor once" do
    s = GameScenario.new(goals: [ "mayors" ])
    s.give_city_halls(0, 1)
    center = [ 5, 5 ]
    s.place_settlement(0, at: [ 5, 12 ]) # with the cluster's 3 hexes in row 5: four, a Mayor
    engine = engine_for(s)
    cluster = Tiles::Location::CityHallTile.new(0).cluster_hexes(*center, s.game.board_contents)

    engine.place_piece(:city_hall, cluster, by: player(s, 0))

    assert cluster.all? { |hex| s.game.board_contents.city_hall_at?(*hex) }
    assert_equal 0, player(s, 0).city_halls_remaining
    assert_equal [ "[5, 5]" ], s.game.moves.where(action: "place_city_hall").pluck(:to)
    assert_equal [ 5 ], player(s, 0).supply["mayors"]
    assert_equal 1, s.game.moves.where(action: "claim_mayor").count
  end

  test "removing another player's piece returns it to its owner and logs the remover" do
    s = GameScenario.new
    s.place_ship(1, at: [ 5, 5 ])
    engine = engine_for(s)
    ships_before = player(s, 1).ships_remaining

    engine.remove_piece([ 5, 5 ], by: player(s, 0))

    assert_nil s.game.board_contents.player_at(5, 5)
    assert_equal ships_before + 1, player(s, 1).ships_remaining
    move = s.game.moves.last
    assert_equal [ "remove_ship", player(s, 0).id, "player_1_supply" ], [ move.action, move.game_player_id, move.to ]
  end

  test "a settlement set aside withdraws the ending its empty supply triggered" do
    s = GameScenario.new
    s.place_settlement(0, at: [ 5, 5 ])
    s.set_settlements(0, 0)
    s.game.update!(end_trigger_count: 1)
    engine = engine_for(s)

    engine.remove_piece([ 5, 5 ], by: player(s, 0), to: :set_aside)

    assert_equal 0, s.game.end_trigger_count
    assert_equal 1, player(s, 0).set_aside_settlements_count
    assert_equal 0, player(s, 0).settlements_remaining
  end

  test "a discarded piece goes nowhere" do
    s = GameScenario.new
    s.place_settlement(0, at: [ 5, 5 ])
    engine = engine_for(s)

    assert_no_changes -> { player(s, 0).supply.deep_dup } do
      engine.remove_piece([ 5, 5 ], by: player(s, 0), to: :discard)
    end
    assert_nil s.game.board_contents.player_at(5, 5)
  end

  test "a move logs one step and picks up a tile next to the destination" do
    s = GameScenario.new
    tile_hex = s.empty_hexes("G", 1).first
    destination = s.neighbors(tile_hex).find { |n| s.owner_at(n).nil? && Tiles::Tile::BUILDABLE_TERRAIN.include?(s.terrain_at(n)) }
    source = s.neighbors(destination).find { |n| n != tile_hex && s.owner_at(n).nil? && (s.neighbors(n) & [ tile_hex ]).empty? }
    s.place_tile("OasisTile", at: tile_hex)
    s.place_settlement(0, at: source)
    engine = engine_for(s)

    engine.move_piece(source, destination, by: player(s, 0))

    assert_equal 0, s.game.board_contents.player_at(*destination)
    assert_equal "#{player(s, 0).player.handle} moved their settlement to #{Coordinate.new(*destination).to_key}",
                 s.game.moves.find_by(action: "move_settlement").message
    assert_includes player(s, 0).tiles.map { |t| t["klass"] }, "OasisTile"
  end

  test "a refused click changes and saves nothing" do
    s = GameScenario.new(hands: { 0 => "G" })
    spot = s.empty_hexes("C", 1).first
    board_before = s.game.reload.board_contents_before_type_cast

    result = TurnEngine.new(s.game).click(Coordinate.new(*spot))

    assert_kind_of String, result
    s.game.reload
    assert_equal board_before, s.game.board_contents_before_type_cast
    assert_equal 0, s.game.moves.count
    assert_equal Game::SETTLEMENTS_PER_PLAYER, player(s, 0).reload.settlements_remaining
  end
end
