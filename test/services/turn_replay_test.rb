require "test_helper"

class TurnReplayTest < ActiveSupport::TestCase
  setup { @scenario = GameScenario.new }

  def game = Game.find(@scenario.game.id)
  def replay(order) = TurnReplay.new(game, game.game_players.find { |gp| gp.order == order })
  def built = @scenario.buildable_cells.first.tap { |hex| @scenario.build_settlement(at: hex) }

  def play_turn(builds = 3)
    hexes = Array.new(builds) { built }
    @scenario.set_mandatory(0)
    @scenario.end_turn
    hexes
  end

  # Applies the hexes to a drawn board, as the browser does.
  def show(board, hexes) = hexes.each { |html| board[html[/map-cell-\d+-\d+/]] = html }

  def drawn
    fresh = game.tap(&:instantiate)
    GameBroadcaster.split_hexes(ApplicationController.render(partial: "games/board", formats: [ :html ], locals: { game: fresh })).first
  end

  test "nothing to replay until another player ends a turn" do
    assert_not replay(0).available?
    play_turn
    assert_not replay(0).available?, "my own turn is not replayed to me"
    assert replay(1).available?
    assert_equal({ start: [], steps: [] }, replay(0).as_json)
  end

  test "goes back to the end of my last turn, then plays each build in order" do
    play_turn
    before = drawn
    hexes = play_turn
    mine = built # already playing on: not part of their turn, so rewound too

    result = replay(0).as_json
    board = drawn
    show(board, result[:start])
    assert_equal before, board
    assert_includes result[:start].join, "map-cell-#{mine.join('-')}"

    assert_equal hexes.map { |hex| hex.join("-") }, result[:steps].map { |s| s[:to] }
    assert_equal [ nil ], result[:steps].map { |s| s[:from] }.uniq
    assert_equal [ game.game_players.find { |gp| gp.order == 1 }.id ], result[:steps].map { |s| s[:player] }.uniq
    result[:steps].each do |step|
      show(board, step[:hexes])
      assert_includes board["map-cell-#{step[:to]}"], "hex-settlement"
    end
  end

  test "an undone build is not replayed" do
    play_turn
    built
    @scenario.undo
    hexes = play_turn(2)
    assert_equal hexes.map { |hex| hex.join("-") }, replay(0).as_json[:steps].map { |s| s[:to] }
  end

  test "a warrior also redraws the hexes it blocks, and a removed piece leaves its hex" do
    play_turn
    @scenario.place_warrior(1, at: [ 5, 5 ])
    @scenario.give_tile(1, "BarracksTile", from: [ 0, 0 ])
    @scenario.activate_tile(:barracks)
    @scenario.remove_meeple(at: [ 5, 5 ])
    @scenario.set_mandatory(0)
    @scenario.end_turn

    step = replay(0).as_json[:steps].sole
    assert_equal [ "5-5", nil ], step.values_at(:from, :to)
    assert_operator step[:hexes].size, :>, 1
    assert_no_match(/warrior-blocked|popup/, step[:hexes].join)
  end

  test "neither the deck nor a hand leaves the server" do
    play_turn
    play_turn
    assert_equal %i[start steps], replay(0).as_json.keys
    assert_equal %i[message player from to hexes], replay(0).as_json[:steps].first.keys
  end
end
