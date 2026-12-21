require "test_helper"

# After the first broadcast of a game, a board update sends only the hexes whose HTML changed;
# the whole board goes out when nothing was sent before, when something outside the hexes changed,
# and when the turn passes (which also repairs a page that missed a message).
class BoardHexDiffTest < ActiveSupport::TestCase
  setup do
    @cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @scenario = GameScenario.new
    @game = @scenario.game
  end

  teardown { Rails.cache = @cache }

  def board_streams
    capture_turbo_stream_broadcasts("game_#{@game.id}") { yield if block_given?; GameBroadcaster.new(@game).game_update }
      .select { |s| s["target"].to_s.then { |t| t == "board" || t.start_with?("map-cell-") } }
  end

  def targets(streams) = streams.map { |s| [ s["action"], s["target"] ] }

  test "the first broadcast sends the whole board" do
    assert_equal [ [ "update", "board" ] ], targets(board_streams)
  end

  test "a build sends just the built hex, drawn as a full render draws it" do
    board_streams
    hex = @scenario.buildable_cells.first
    streams = board_streams { @scenario.build_settlement(at: hex) }

    id = "map-cell-#{hex.join('-')}"
    assert_equal [ [ "replace", id ] ], targets(streams)
    full = Nokogiri::HTML5.fragment(ApplicationController.render(partial: "games/board", formats: [ :html ], locals: { game: @game }))
    sent = streams.first.at("template").inner_html.strip
    assert_equal full.at_css("##{id}").to_html, sent
    assert_includes sent, "hex-settlement"
  end

  test "an undo sends back just the hex it emptied" do
    hex = @scenario.buildable_cells.first
    @scenario.build_settlement(at: hex)
    board_streams
    assert_equal [ [ "replace", "map-cell-#{hex.join('-')}" ] ], targets(board_streams { @scenario.undo })
  end

  test "a change outside the hexes sends the whole board" do
    board_streams
    gp = @game.game_players.first
    gp.update!(supply: gp.supply.merge("mayors" => [ 3 ]))
    assert_equal [ [ "update", "board" ] ], targets(board_streams { @game.board_unchanged = false })
  end

  test "the turn passing sends the whole board" do
    board_streams
    @scenario.set_mandatory(0)
    assert_equal [ [ "update", "board" ] ], targets(board_streams { @scenario.end_turn })
  end

  test "without the last board sent (a cold cache) the whole board goes out" do
    board_streams
    Rails.cache.clear
    hex = @scenario.buildable_cells.first
    assert_equal [ [ "update", "board" ] ], targets(board_streams { @scenario.build_settlement(at: hex) })
  end
end
