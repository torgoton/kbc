require "test_helper"

# With caching on, each hex's HTML is remembered by what the hex partial reads (GamesHelper#board_hex).
# Whatever is on the board, the remembered board must be the board the partial draws afresh.
class BoardHexMemoTest < ActiveSupport::TestCase
  setup do
    @caching = ActionController::Base.perform_caching
    GamesHelper::HEX_MEMO.clear
    @scenario = GameScenario.new
    s = @scenario
    s.place_warrior(0, at: [ 5, 5 ])
    s.place_settlement(1, at: [ 5, 6 ])
    s.place_ship(0, at: [ 8, 8 ])
    s.place_wagon(0, at: [ 9, 9 ])
    s.place_tile("FarmTile", at: [ 2, 2 ])
    s.place_city_hall_hex(1, at: [ 3, 3 ])
    s.place_scout_for(1, at: [ 4, 4 ])
    change_board { |contents| contents.place_wall(6, 6) }
  end

  teardown { ActionController::Base.perform_caching = @caching }

  def change_board
    game = @scenario.game
    game.board_contents_will_change!
    yield game.board_contents
    game.board = nil
    game.save!
  end

  def board(caching:)
    ActionController::Base.perform_caching = caching
    game = Game.find(@scenario.game.id)
    game.instantiate
    ApplicationController.render(partial: "games/board", formats: [ :html ], locals: { game: })
  end

  def assert_remembered_board_is_drawn_afresh
    board(caching: true)
    assert_equal board(caching: false), board(caching: true)
  end

  test "pieces, tiles, walls and warrior-blocked hexes" do
    assert_includes board(caching: false), "warrior-blocked"
    assert_remembered_board_is_drawn_afresh
  end

  test "the pieces change" do
    board(caching: true)
    change_board do |contents|
      contents.remove(5, 5) # no longer blocks its neighbours
      contents.place_tile(2, 2, "FarmTile", 1)
      contents.place_settlement(7, 7, 0)
    end
    assert_remembered_board_is_drawn_afresh
  end

  test "a meeple tile is activated, then the turn passes" do
    board(caching: true)
    @scenario.game.update!(current_action: { "type" => "barracks", "klass" => "BarracksTile" })
    assert_includes board(caching: false), "meeple-popup"
    assert_remembered_board_is_drawn_afresh
    @scenario.make_current(1)
    assert_remembered_board_is_drawn_afresh
  end

  test "a decree marks its hexes" do
    board(caching: true)
    @scenario.game.update!(decree: { "name" => "volcano", "hex" => [ 12, 3 ] })
    assert_includes board(caching: false), "volcano-icon"
    assert_remembered_board_is_drawn_afresh
  end

  test "a change redraws only the hexes it touched" do
    board(caching: true)
    remembered = GamesHelper::HEX_MEMO.size
    board(caching: true)
    assert_equal remembered, GamesHelper::HEX_MEMO.size
    @scenario.place_settlement(0, at: [ 0, 0 ])
    board(caching: true)
    assert_equal remembered + 1, GamesHelper::HEX_MEMO.size
  end
end
