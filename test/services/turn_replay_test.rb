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
    assert_equal({ start: [], panels: {}, steps: [] }, replay(0).as_json)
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

    picked, step = replay(0).as_json[:steps]
    assert_empty picked[:hexes], "picking the tile up only lights it in the panel"
    assert_match(/tile-active/, picked[:panels].values.sole)
    assert picked[:message].present?
    assert_equal [ "5-5", nil ], step.values_at(:from, :to)
    assert_operator step[:hexes].size, :>, 1
    assert_no_match(/warrior-blocked|popup/, step[:hexes].join)
  end

  test "panels go back too, then follow each move: supply and tiles" do
    play_turn
    @scenario.give_tile(1, "BarracksTile", from: [ 0, 0 ])
    them, me = ids(1), ids(0)
    supply = game.game_players.find { |gp| gp.order == 1 }.settlements_remaining
    play_turn

    result = replay(0).as_json
    assert_equal 6, result[:panels].size
    assert_includes result[:panels]["#{them} .player-tiles"], "barracks"
    counts = [ result[:panels], *result[:steps].map { |s| s[:panels] } ].map { |p| settlements(p["#{them} .player-stats"]) }
    assert_equal [ supply, supply - 1, supply - 2, supply - 3 ], counts
    assert result[:steps].none? { |s| s[:panels].key?("#{me} .player-stats") }, "my supply did not change"
  end

  test "scores are those of the position shown" do
    play_turn
    play_turn
    result = replay(0).as_json
    shown = result[:steps].reduce(result[:panels]) { |panels, step| panels.merge(step[:panels]) }
    last = game.moves.where(action: "end_turn").order(:id).last.snapshot_before
    { result[:panels] => first_replayed.snapshot_before, shown => last }.each do |panels, snapshot|
      totals = game.scores_at(snapshot)
      [ 0, 1 ].each do |order|
        assert_equal totals[order.to_s]["total"], text(panels["#{ids(order)} .score-container"], ".player-score").to_i
      end
    end
  end

  test "neither the deck nor a hidden hand leaves the server" do
    @scenario = GameScenario.new(players: 3, hands: { 0 => "D", 1 => "F", 2 => "C" })
    play_turn
    play_turn
    play_turn

    result = replay(0).as_json
    assert_equal %i[start panels steps], result.keys
    assert_equal %i[message player from to hexes panels], result[:steps].first.keys

    # Each player's hand shows on their own turn only; mine always does.
    turn = 1
    [ result[:panels], *result[:steps].map { |s| s[:panels] } ].reduce({}) do |shown, panels|
      shown = shown.merge(panels)
      cards = [ 0, 1, 2 ].map { |order| text(shown["#{ids(order)} .player-stats"], ".player-card") }
      turn = 2 if cards[2] != "Z"
      assert_not_equal "Z", cards[0]
      assert_equal "Z", cards[3 - turn]
      assert_equal({ 1 => "F", 2 => "C" }[turn], cards[turn])
      shown
    end
    assert_equal 2, turn
  end

  private

  def ids(order) = "#game_player_#{game.game_players.find { |gp| gp.order == order }.id}"
  def text(html, css) = Nokogiri::HTML5.fragment(html).at_css(css).text.strip
  def settlements(html) = text(html, ".settlement-count").to_i
  def first_replayed = game.moves.where(game_player: game.game_players.find { |gp| gp.order == 1 }).where.not(snapshot_before: nil).order(:id).first
end
