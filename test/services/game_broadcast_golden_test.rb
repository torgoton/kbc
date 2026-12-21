require "test_helper"

# Pins what a game update sends and where, so the code that sends it can move without changing it.
class GameBroadcastGoldenTest < ActiveSupport::TestCase
  PUBLIC = %w[turn-state common-resources board island-control log].freeze

  def sent(players)
    scenario = GameScenario.new(players:)
    game = scenario.game.reload
    game.instance_variable_set(:@my_games_stale, false)
    ids = game.game_players.map(&:id)
    streams = [ "game_#{game.id}" ] + ids.flat_map { |id| [ "game_player_#{id}_private", "game_player_#{id}" ] }
    streams.to_h do |stream|
      [ stream.sub(/\d+/) { |n| ids.include?(n.to_i) ? "P#{ids.index(n.to_i)}" : "G" },
        capture_turbo_stream_broadcasts(stream) { update(game) }.map { |s| s["target"].sub(/\d+/) { |n| ids.include?(n.to_i) ? "P#{ids.index(n.to_i)}" : n } } ]
    end
  end

  def update(game) = GameBroadcaster.new(game).game_update

  test "two players" do
    got = sent(2)
    assert_equal PUBLIC, got["game_G"]
    assert_equal %w[game_player_P0 game_player_P1 end-turn-area], got["game_player_P0_private"]
    assert_equal %w[game_player_P0 game_player_P1], got["game_player_P1_private"]
    assert_equal %w[game_player_P0], got["game_player_P0"]
    assert_equal %w[game_player_P1], got["game_player_P1"]
  end

  test "four players: 5 public + 4 x 4 panels + the current player's end turn + 4 observer panels" do
    got = sent(4)
    assert_equal PUBLIC, got["game_G"]
    panels = %w[game_player_P0 game_player_P1 game_player_P2 game_player_P3]
    4.times do |i|
      assert_equal i.zero? ? panels + %w[end-turn-area] : panels, got["game_player_P#{i}_private"]
      assert_equal [ "game_player_P#{i}" ], got["game_player_P#{i}"]
    end
  end

  test "Game owns no broadcast code" do
    own = Game.instance_methods(false) + Game.private_instance_methods(false)
    assert_empty own.grep(/\Abroadcast_|render_player_panel/)
    assert_not Game.const_defined?(:SOUND_KEY_FORMAT, false)
  end
end
