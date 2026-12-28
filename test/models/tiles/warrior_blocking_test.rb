require "test_helper"

class Tiles::WarriorBlockingTest < ActiveSupport::TestCase
  BoardStub = Struct.new(:terrain) do
    def terrain_at(_row, _col) = terrain
  end

  {
    Tiles::Location::LighthouseTile => [ "W", "ship" ],
    Tiles::Location::WagonTile      => [ "G", "wagon" ],
    Tiles::Location::BarracksTile   => [ "G", "warrior" ],
    Tiles::Location::CityHallTile   => [ "G", "city_hall" ],
    Tiles::Location::ScoutCabinTile => [ "G", "scout" ]
  }.each do |klass, (terrain, piece)|
    test "a warrior blocks #{piece} placement next to it" do
      state = BoardState.new
      state.place_settlement(10, 8, 0)
      state.place_warrior(10, 10, 1)
      board = with_terrain(state, BoardStub.new(terrain))

      destinations = klass.new(1).valid_destinations(board_contents: board, player_order: 0, supply: Hash.new(1))

      assert_not_empty destinations
      assert_empty destinations & state.neighbors(10, 10)
    end
  end

  # Meeple placement never waives adjacency.
  { Tiles::Location::LighthouseTile => "W", Tiles::Location::WagonTile => "G", Tiles::Location::BarracksTile => "G" }.each do |klass, terrain|
    test "#{klass.name.demodulize} has nowhere to go when every adjacent hex is blocked" do
      state = BoardState.new
      state.place_settlement(5, 5, 0)
      state.cells.select { |cell| BoardState.distance(cell, [ 5, 5 ]) == 2 }.each { |r, c| state.place_warrior(r, c, 1) }
      board = with_terrain(state, BoardStub.new(terrain))

      assert_empty klass.new(1).valid_destinations(board_contents: board, player_order: 0, supply: Hash.new(1))
      assert_not klass.new(1).activatable?(board_contents: board, player_order: 0, supply: Hash.new(1))
    end
  end

  test "a ship next to a warrior can move away" do
    state = BoardState.new
    state.place_ship(10, 9, 0)
    state.place_warrior(10, 10, 1)
    board = with_terrain(state, BoardStub.new("W"))
    tile = Tiles::Location::LighthouseTile.new(1)

    assert state.warrior_blocked?(10, 9)
    assert tile.activatable?(board_contents: board, player_order: 0)
    destinations = tile.valid_destinations(from_row: 10, from_col: 9, board_contents: board, player_order: 0)
    assert_includes destinations, [ 10, 8 ]
    assert_empty destinations & state.neighbors(10, 10)
  end
end
