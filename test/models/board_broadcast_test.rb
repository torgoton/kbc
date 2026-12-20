require "test_helper"

# An action that leaves what the board shows as it was skips the board partial in its broadcast
# (see Game.board_render_key); everything else, and every broadcast outside an action, renders it.
class BoardBroadcastTest < ActiveSupport::TestCase
  setup { @scenario = GameScenario.new }

  def build_hex = @scenario.buildable_cells.first

  def board_sent_after
    streams = capture_turbo_stream_broadcasts("game_#{@scenario.game.id}") { yield; GameBroadcaster.new(@scenario.game).game_update }
    streams.any? { |s| s["target"] == "board" }
  end

  test "a broadcast outside an action renders the board" do
    assert board_sent_after { }
  end

  test "building renders the board" do
    assert board_sent_after { @scenario.build_settlement(at: build_hex) }
  end

  test "undoing a build renders the board" do
    @scenario.build_settlement(at: build_hex)
    assert board_sent_after { @scenario.undo }
  end

  test "ending the turn renders the board" do
    @scenario.set_mandatory(0)
    assert board_sent_after { @scenario.end_turn }
  end

  test "selecting a tile that changes no hex skips the board" do
    @scenario.give_cathedral(0, count: 2)
    @scenario.set_mandatory(0)
    refute board_sent_after { @scenario.activate_special_tile("CathedralTile", mode: "add") }
  end

  test "selecting a meeple tile renders the board, which draws the meeples' popups" do
    @scenario.give_tile(0, "BarracksTile", from: [ 0, 0 ])
    @scenario.place_warrior(0, at: build_hex)
    @scenario.set_mandatory(0)
    assert board_sent_after { @scenario.activate_tile(:barracks) }
  end

  test "the flag is spent by the broadcast that uses it" do
    @scenario.give_cathedral(0, count: 2)
    @scenario.set_mandatory(0)
    @scenario.activate_special_tile("CathedralTile", mode: "add")
    GameBroadcaster.new(@scenario.game).game_update
    assert board_sent_after { }
  end

  # If a board partial starts reading something else from the game, Game.board_render_key must
  # cover it (or it is fixed for the whole game), then add it here.
  test "the board partials read only what board_render_key covers" do
    partials = %w[board quadrant hex cell_content settlement mayor_markers island scout ship warrior wagon]
    read = partials.flat_map { |p| File.read(Rails.root.join("app/views/games/_#{p}.html.erb")).scan(/\bgame\.(\w+)/).flatten }.uniq.sort
    covered = %w[active_klass board board_contents current_action current_player game_players]
    fixed = %w[cave_hexes ferry_hex volcano_hex]
    assert_empty read - covered - fixed
  end
end
