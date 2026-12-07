require "test_helper"

# One meeple placement can score two callback goals at once: Ambassadors (+1,
# next to an opponent) and Shepherds (+2, no empty same-terrain neighbor).
# Covers the warrior (Barracks), wagon and ship (Lighthouse) on the
# Barracks / Crossroads section (13), the top-left board.
class AmbassadorsShepherdsMeeplesScenarioTest < ActiveSupport::TestCase
  BARRACKS_HEX = [ 3, 3 ].freeze

  PIECES = {
    warrior: { tile: "BarracksTile",   action: :barracks,   spot: [ 0, 0 ], terrain: "G", give: ->(s) { s.give_warriors(0, 1) } },
    wagon:   { tile: "WagonTile",      action: :wagon,      spot: [ 0, 0 ], terrain: "G", give: ->(s) { s.game_player(0).tap { |gp| gp.add_wagons!(1) }.save! } },
    ship:    { tile: "LighthouseTile", action: :lighthouse, spot: [ 0, 5 ], terrain: "W", give: ->(s) { s.game_player(0).tap { |gp| gp.add_ships!(1) }.save! } }
  }.freeze

  def scenario_for(cfg)
    s = GameScenario.new(
      boards: [ [ 13, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ],
      goals: [ "ambassadors", "shepherds" ],
      hands: { 0 => "G", 1 => "D" }
    )
    assert_equal "L", s.terrain_at(BARRACKS_HEX) # section 13's Barracks location hex
    assert_equal cfg[:terrain], s.terrain_at(cfg[:spot])

    # Own settlement to place next to; opponent fills the other same-terrain neighbors: no empty
    # same-terrain hex, and an adjacent opponent.
    own, *others = s.neighbors(cfg[:spot]).sort_by { |n| s.terrain_at(n) == cfg[:terrain] ? 1 : 0 }
    s.place_settlement(0, at: own)
    same = others.select { |n| s.terrain_at(n) == cfg[:terrain] }
    same.each { |n| s.place_settlement(1, at: n) }
    cfg[:give].call(s)
    s.give_tile(0, cfg[:tile], from: BARRACKS_HEX)
    s.activate_tile(cfg[:action])
    assert_includes s.buildable_cells, cfg[:spot]
    s
  end

  PIECES.each do |piece, cfg|
    test "placing a #{piece} scores both Ambassadors and Shepherds" do
      s = scenario_for(cfg)
      assert_equal 0, s.score_for("ambassadors", 0)
      assert_equal 0, s.score_for("shepherds", 0)

      s.move_meeple_step(to: cfg[:spot])

      assert_equal piece.to_s, s.meeple_at(cfg[:spot])
      assert_equal 0, s.owner_at(cfg[:spot])
      assert_equal 1, s.score_for("ambassadors", 0)
      assert_equal 2, s.score_for("shepherds", 0)
    end

    test "undoing the #{piece} takes both goal points back" do
      s = scenario_for(cfg)
      s.move_meeple_step(to: cfg[:spot])

      s.undo

      assert_nil s.meeple_at(cfg[:spot])
      assert_equal 0, s.score_for("ambassadors", 0)
      assert_equal 0, s.score_for("shepherds", 0)
    end
  end
end
