require "test_helper"
require "turbo/broadcastable/test_helper"
require_relative "mayors_test"

# The controller broadcasts right after the engine mutates the in-memory game,
# so the board must show the new Mayor marker without a page refresh.
class MayorsBroadcastTest < ActiveSupport::TestCase
  include Turbo::Broadcastable::TestHelper

  test "broadcast board includes the marker claimed in the same request" do
    t = MayorsScenarioTest.new("x").setup_row
    game = Game.find(t.scenario.game.id)
    game.instantiate
    TurnEngine.new(game).click(Coordinate.new(*t.last))

    streams = capture_turbo_stream_broadcasts("game_#{game.id}") { GameBroadcaster.new(game).game_update }
    board = streams.find { |stream| stream["target"] == "board" }.to_s

    assert_includes board, "mayor-marker\""
  end
end
