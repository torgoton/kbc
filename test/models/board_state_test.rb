require "test_helper"

class BoardStateTest < ActiveSupport::TestCase
  test "player_at returns player after place_settlement" do
    state = BoardState.new
    state.place_settlement(2, 7, 0)
    assert_equal 0, state.player_at(2, 7)
  end

  test "empty? is true for unoccupied cell and false after placing settlement" do
    state = BoardState.new
    assert state.empty?(2, 7)
    state.place_settlement(2, 7, 0)
    assert_not state.empty?(2, 7)
  end

  test "remove clears a cell" do
    state = BoardState.new
    state.place_settlement(2, 7, 0)
    state.remove(2, 7)
    assert state.empty?(2, 7)
    assert_nil state.player_at(2, 7)
  end

  test "tile_qty and tile_klass read tile cells" do
    state = BoardState.new
    state.place_tile(5, 3, "OasisTile", 2)
    assert_equal 2, state.tile_qty(5, 3)
    assert_equal "OasisTile", state.tile_klass(5, 3)
    assert_equal 0, state.tile_qty(0, 0)
    assert_nil state.tile_klass(0, 0)
  end

  test "decrement_tile and increment_tile mutate qty" do
    state = BoardState.new
    state.place_tile(5, 3, "OasisTile", 2)
    state.decrement_tile(5, 3)
    assert_equal 1, state.tile_qty(5, 3)
    state.decrement_tile(5, 3)
    assert_equal 0, state.tile_qty(5, 3)
    state.increment_tile(5, 3)
    assert_equal 1, state.tile_qty(5, 3)
  end

  test "decrement_tile raises when qty is already 0" do
    state = BoardState.new
    state.place_tile(5, 3, "OasisTile", 0)
    assert_raises(ArgumentError) { state.decrement_tile(5, 3) }
  end

  test "move_settlement is atomic: source cleared, destination placed" do
    state = BoardState.new
    state.place_settlement(2, 7, 1)
    state.move_settlement(2, 7, 4, 3)
    assert state.empty?(2, 7)
    assert_equal 1, state.player_at(4, 3)
  end

  test "neighbors returns in-bounds adjacent cells for even row" do
    state = BoardState.new
    # from game.rb comment: [10,10] adjacent to [[10,9],[10,11],[9,9],[9,10],[11,9],[11,10]]
    assert_equal [ [ 10, 9 ], [ 10, 11 ], [ 9, 9 ], [ 9, 10 ], [ 11, 9 ], [ 11, 10 ] ].sort, state.neighbors(10, 10).sort
  end

  test "neighbors returns in-bounds adjacent cells for odd row" do
    state = BoardState.new
    # from game.rb comment: [9,10] adjacent to [[9,9],[9,11],[8,10],[8,11],[10,10],[10,11]]
    assert_equal [ [ 9, 9 ], [ 9, 11 ], [ 8, 10 ], [ 8, 11 ], [ 10, 10 ], [ 10, 11 ] ].sort, state.neighbors(9, 10).sort
  end

  test "neighbors clips out-of-bounds neighbors at corner" do
    state = BoardState.new
    # [0,0] is even row; offsets produce [0,-1],[0,1],[-1,-1],[-1,0],[1,-1],[1,0]
    # only [0,1] and [1,0] are in bounds
    assert_equal [ [ 0, 1 ], [ 1, 0 ] ].sort, state.neighbors(0, 0).sort
  end

  test "dump and load round-trip preserves all cells" do
    state = BoardState.new
    state.place_settlement(2, 7, 0)
    state.place_tile(5, 3, "OasisTile", 2)
    state.place_tile(6, 4, "PaddockTile", 0)

    reloaded = BoardState.load(BoardState.dump(state))

    assert_equal 0, reloaded.player_at(2, 7)
    assert_equal "OasisTile", reloaded.tile_klass(5, 3)
    assert_equal 2, reloaded.tile_qty(5, 3)
    assert_equal "PaddockTile", reloaded.tile_klass(6, 4)
    assert_equal 0, reloaded.tile_qty(6, 4)
    assert reloaded.empty?(0, 0)
  end

  test "neighbors_where filters by block" do
    state = BoardState.new
    state.place_settlement(9, 9, 0)
    occupied = state.neighbors_where(9, 10) { |r, c| !state.empty?(r, c) }
    assert_equal [ [ 9, 9 ] ], occupied
  end

  test "locations_with_remaining_tiles returns coordinates of tiles with qty > 0" do
    state = BoardState.new
    state.place_tile(5, 3, "OasisTile", 2)
    state.place_tile(6, 4, "PaddockTile", 0)
    state.place_settlement(2, 7, 0)
    assert_equal [ [ 5, 3 ] ], state.locations_with_remaining_tiles
  end

  test "settlements_for returns coordinates for that player only" do
    state = BoardState.new
    state.place_settlement(2, 7, 0)
    state.place_settlement(3, 4, 0)
    state.place_settlement(5, 1, 1)
    assert_equal [ [ 2, 7 ], [ 3, 4 ] ].sort, state.settlements_for(0).sort
    assert_equal [ [ 5, 1 ] ], state.settlements_for(1)
    assert_equal [], state.settlements_for(2)
  end

  # City Hall tests
  test "place_city_hall_hex makes hex non-empty and owned by player" do
    state = BoardState.new
    state.place_city_hall_hex(4, 4, 0)
    assert_not state.empty?(4, 4)
    assert_equal 0, state.player_at(4, 4)
  end

  test "city_hall_at? returns true for city hall hex and false for others" do
    state = BoardState.new
    state.place_city_hall_hex(4, 4, 0)
    state.place_settlement(5, 5, 0)
    assert state.city_hall_at?(4, 4)
    assert_not state.city_hall_at?(5, 5)
    assert_not state.city_hall_at?(0, 0)
  end

  test "city_hall hexes appear in settlements_for" do
    state = BoardState.new
    state.place_city_hall_hex(4, 4, 0)
    state.place_settlement(5, 5, 0)
    assert_includes state.settlements_for(0), [ 4, 4 ]
    assert_includes state.settlements_for(0), [ 5, 5 ]
  end

  test "city_hall hex is not available for building" do
    state = BoardState.new
    state.place_city_hall_hex(4, 4, 0)
    assert_not state.available_for_building?(4, 4)
  end

  test "dump/load round-trips city_hall hex preserving city_hall flag" do
    state = BoardState.new
    state.place_city_hall_hex(4, 4, 0)
    reloaded = BoardState.load(BoardState.dump(state))
    assert reloaded.city_hall_at?(4, 4)
    assert_equal 0, reloaded.player_at(4, 4)
  end

  # Warrior tests
  test "place_warrior stores warrior at cell" do
    state = BoardState.new
    state.place_warrior(3, 5, 0)
    assert_not state.empty?(3, 5)
    assert_equal 0, state.player_at(3, 5)
    assert_equal "warrior", state.meeple_at(3, 5)
  end

  test "meeple_at returns nil for regular settlement" do
    state = BoardState.new
    state.place_settlement(3, 5, 0)
    assert_nil state.meeple_at(3, 5)
  end

  test "meeple_at returns nil for empty cell" do
    assert_nil BoardState.new.meeple_at(0, 0)
  end

  test "warriors_for returns coordinates of warriors for a player" do
    state = BoardState.new
    state.place_warrior(2, 7, 0)
    state.place_settlement(3, 4, 0)
    state.place_warrior(5, 1, 1)
    assert_equal [ [ 2, 7 ] ], state.warriors_for(0)
    assert_equal [ [ 5, 1 ] ], state.warriors_for(1)
  end

  test "settlements_for includes warriors" do
    state = BoardState.new
    state.place_settlement(2, 7, 0)
    state.place_warrior(3, 4, 0)
    assert_equal [ [ 2, 7 ], [ 3, 4 ] ].sort, state.settlements_for(0).sort
  end

  test "warrior_blocked? is false when no warriors on board" do
    state = BoardState.new
    assert_not state.warrior_blocked?(5, 5)
  end

  test "warrior_blocked? is true for hexes adjacent to a warrior" do
    state = BoardState.new
    state.place_warrior(10, 10, 0)
    # [10,10] is even row; neighbors are [10,9],[10,11],[9,9],[9,10],[11,9],[11,10]
    assert state.warrior_blocked?(10, 9)
    assert state.warrior_blocked?(9, 10)
    assert_not state.warrior_blocked?(10, 10) # warrior's own hex is occupied, not "blocked"
    assert_not state.warrior_blocked?(0, 0)
  end

  test "available_for_building? is false when occupied" do
    state = BoardState.new
    state.place_settlement(3, 5, 0)
    assert_not state.available_for_building?(3, 5)
  end

  test "available_for_building? is false when warrior-adjacent" do
    state = BoardState.new
    state.place_warrior(10, 10, 0)
    assert_not state.available_for_building?(10, 9)
  end

  test "available_for_building? is true for empty non-blocked hex" do
    state = BoardState.new
    state.place_warrior(10, 10, 0)
    assert state.available_for_building?(5, 5)
  end

  test "dump/load round-trip preserves warrior meeple type" do
    state = BoardState.new
    state.place_warrior(3, 5, 1)
    reloaded = BoardState.load(BoardState.dump(state))
    assert_equal 1, reloaded.player_at(3, 5)
    assert_equal "warrior", reloaded.meeple_at(3, 5)
  end

  # Ship tests
  test "place_ship stores ship meeple at cell" do
    state = BoardState.new
    state.place_ship(3, 5, 0)
    assert_equal "ship", state.meeple_at(3, 5)
  end

  test "ships_for returns coordinates of ships for a player" do
    state = BoardState.new
    state.place_ship(2, 7, 0)
    state.place_ship(5, 1, 1)
    assert_equal [ [ 2, 7 ] ], state.ships_for(0)
    assert_equal [ [ 5, 1 ] ], state.ships_for(1)
  end

  test "ship_at? is true for ship cell" do
    state = BoardState.new
    state.place_ship(4, 4, 0)
    assert state.ship_at?(4, 4)
  end

  test "ship_at? is false for warrior cell" do
    state = BoardState.new
    state.place_warrior(4, 4, 0)
    assert_not state.ship_at?(4, 4)
  end

  test "ship_at? is false for empty cell" do
    assert_not BoardState.new.ship_at?(0, 0)
  end

  test "settlements_for includes ships" do
    state = BoardState.new
    state.place_ship(3, 4, 0)
    assert_includes state.settlements_for(0), [ 3, 4 ]
  end

  test "terrain_at delegates to the attached terrain source" do
    source = Struct.new(:m) do
      def terrain_at(row, col) = m.fetch([ row, col ], "G")
    end.new({ [ 1, 2 ] => "W" })
    state = BoardState.new
    state.terrain_source = source

    assert_equal "W", state.terrain_at(1, 2)
    assert_equal "G", state.terrain_at(0, 0)
  end

  test "terrain_at raises when no terrain source is attached" do
    assert_raises(RuntimeError) { BoardState.new.terrain_at(0, 0) }
  end

  test "dup carries the terrain source" do
    source = Struct.new(:x) { def terrain_at(_r, _c) = "T" }.new(nil)
    state = BoardState.new
    state.terrain_source = source
    assert_equal "T", state.dup.terrain_at(5, 5)
  end

  # Scouts (Scout Cabin) count as their owner's pieces for adjacency only.
  test "a scout occupies its hex but is not one of the player's settlements" do
    state = BoardState.new
    state.place_scout(2, 7, 0)

    assert_not state.empty?(2, 7)
    assert_equal [ [ 2, 7 ] ], state.scouts_for(0)
    assert_empty state.scouts_for(1)
    assert_empty state.settlements_for(0)
    assert_nil state.player_at(2, 7)
    assert_equal 0, state.tile_qty(2, 7)
  end

  test "adjacency_sources_for is a player's settlements plus their scouts" do
    state = BoardState.new
    state.place_settlement(2, 7, 0)
    state.place_scout(2, 8, 0)
    state.place_settlement(5, 5, 1)
    state.place_scout(6, 6, 1)

    assert_equal [ [ 2, 7 ], [ 2, 8 ] ], state.adjacency_sources_for(0).sort
  end

  test "remove_scouts takes away only that player's scouts" do
    state = BoardState.new
    state.place_scout(2, 8, 0)
    state.place_scout(2, 9, 0)
    state.place_scout(6, 6, 1)
    state.place_settlement(2, 7, 0)

    state.remove_scouts(0)

    assert_empty state.scouts_for(0)
    assert_equal [ [ 6, 6 ] ], state.scouts_for(1)
    assert_equal [ [ 2, 7 ] ], state.settlements_for(0)
  end

  test "buildable_cells_for treats a scout as an adjacency source" do
    state = BoardState.new
    state.terrain_source = Struct.new(:x) { def terrain_at(*) = "G" }.new
    state.place_scout(10, 10, 0)

    cells = state.buildable_cells_for(0, "G")

    assert_equal state.neighbors(10, 10).sort, cells.sort, "only hexes next to the scout, not anywhere"
  end

  test "dump and load round-trip a scout" do
    state = BoardState.new
    state.place_scout(3, 4, 1)

    assert_equal [ [ 3, 4 ] ], BoardState.load(BoardState.dump(state)).scouts_for(1)
  end

  # Terrain by row: row 4 grass, row 5 forest, row 6 water.
  def terrain_state
    state = BoardState.new
    state.terrain_source = Struct.new(:x) { def terrain_at(row, _col) = { 4 => "G", 5 => "F", 6 => "W" }.fetch(row, "G") }.new
    state
  end

  test "buildable_at? needs an empty, unblocked hex of one of the terrains" do
    state = terrain_state
    assert state.buildable_at?(4, 4, "G")
    assert state.buildable_at?(4, 4, %w[F G])
    assert_not state.buildable_at?(4, 4, "F"), "wrong terrain"
    assert_not state.buildable_at?(6, 4, %w[G F]), "water is not a build terrain here"
    state.place_settlement(4, 4, 0)
    assert_not state.buildable_at?(4, 4, "G"), "occupied"
  end

  test "buildable_at? is false next to a warrior" do
    state = terrain_state
    state.place_warrior(4, 5, 1)
    assert_not state.buildable_at?(4, 4, "G")
    assert state.buildable_at?(4, 8, "G")
  end

  test "buildable_neighbors lists the neighbors that are buildable on those terrains" do
    state = terrain_state
    all = state.neighbors(5, 5)
    assert_equal all.select { |r, _| r == 4 }.sort, state.buildable_neighbors(5, 5, "G").sort
    assert_equal all.select { |r, _| r == 5 }.sort, state.buildable_neighbors(5, 5, "F").sort
    assert_equal all.reject { |r, _| r == 6 }.sort, state.buildable_neighbors(5, 5, %w[G F]).sort
    state.place_settlement(*all.find { |r, _| r == 4 }, 0)
    assert_equal all.select { |r, _| r == 4 }.size - 1, state.buildable_neighbors(5, 5, "G").size
  end
end
