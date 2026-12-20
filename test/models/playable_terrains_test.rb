require "test_helper"

# The one rule for which terrains a player may build on right now (CONTEXT.md: playable terrains).
class PlayableTerrainsTest < ActiveSupport::TestCase
  def player(hand:, native_soil: nil)
    game = Game.new(decree: native_soil && { "name" => "native_soil", "terrain" => native_soil })
    GamePlayer.new(hand:, game:)
  end

  def phase(chosen = nil) = TurnPhase::MandatoryBuildPhase.new(chosen_terrain: chosen)

  test "an open one-card hand plays its card" do
    assert_equal [ "G" ], phase.playable_terrains(player(hand: [ "G" ]))
    assert_equal "G", phase.default_terrain(player(hand: [ "G" ]))
    assert_equal "G", phase.effective_terrain(player(hand: [ "G" ]))
  end

  test "an open two-card hand plays either card, and names none" do
    p = player(hand: %w[G F])
    assert_equal %w[G F], phase.playable_terrains(p)
    assert_equal "G", phase.default_terrain(p)
    assert_nil phase.effective_terrain(p)
  end

  test "the terrain locked this turn is the only one playable" do
    p = player(hand: %w[G F])
    assert_equal [ "F" ], phase("F").playable_terrains(p)
    assert_equal "F", phase("F").default_terrain(p)
    assert_equal "F", phase("F").effective_terrain(p)
  end

  test "Native Soil adds its terrain to the hand" do
    p = player(hand: [ "G" ], native_soil: "T")
    assert_equal %w[G T], phase.playable_terrains(p)
    assert_nil phase.effective_terrain(p)
    assert_equal [ "G" ], phase("G").playable_terrains(p)
  end

  test "Native Soil on the card's own terrain is one terrain" do
    p = player(hand: [ "T" ], native_soil: "T")
    assert_equal [ "T" ], phase.playable_terrains(p)
    assert_equal "T", phase.effective_terrain(p)
  end

  test "an empty hand plays nothing" do
    p = player(hand: [])
    assert_empty phase.playable_terrains(p)
    assert_nil phase.default_terrain(p)
    assert_nil phase.effective_terrain(p)
  end

  test "every phase answers the same, whatever it is doing" do
    p = player(hand: %w[G F])
    [ TurnPhase::MandatoryBuildPhase.new(chosen_terrain: "F"),
      TurnPhase::TileBuildPhase.new(action_type: "oracle", klass_name: "OracleTile", chosen_terrain: "F"),
      TurnPhase::SettlementMovePhase.new(action_type: "paddock", klass_name: "PaddockTile", chosen_terrain: "F") ].each do |ph|
      assert_equal [ "F" ], ph.playable_terrains(p), ph.class.name
    end
  end

  # Code that works out "which terrains" itself is the bug this rule exists to prevent.
  test "only the rule reads a hand's terrains" do
    allowed = %w[app/models/game_player.rb app/models/turn_phase.rb app/models/game.rb]
    reads = Dir[Rails.root.join("app/**/*.{rb,erb}")].select { |f| File.read(f).include?("hand_terrains") }
    assert_empty reads.map { |f| f.sub("#{Rails.root}/", "") } - allowed
    assert_equal 1, File.read(Rails.root.join("app/models/turn_phase.rb")).scan("hand_terrains").size
  end
end
