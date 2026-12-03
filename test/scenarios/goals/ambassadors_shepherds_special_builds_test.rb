require "test_helper"

# Canoe reaction and Silo builds are builds like any other: Ambassadors (+1) and Shepherds (+2) score.
class AmbassadorsShepherdsSpecialBuildsScenarioTest < ActiveSupport::TestCase
  GOALS = [ "ambassadors", "shepherds" ].freeze

  # Surround `spot` with `player`'s settlements on its same-terrain neighbors.
  def fill_same_terrain_neighbors(s, spot, player)
    s.neighbors(spot).select { |n| s.terrain_at(n) == s.terrain_at(spot) && s.owner_at(n).nil? }
      .each { |n| s.place_settlement(player, at: n) }
  end

  test "a Silo build scores Ambassadors and Shepherds" do
    s = GameScenario.new(boards: GameScenario::HARVEST_BOARDS, goals: GOALS)
    s.place_settlement(0, at: [ 7, 3 ])
    s.finish_final_round
    s.silo_choice("build")
    spot = s.buildable_cells.first
    fill_same_terrain_neighbors(s, spot, 1)

    s.build_settlement(at: spot)

    assert_equal 1, s.score_for("ambassadors", 0)
    assert_equal 2, s.score_for("shepherds", 0)
  end

  test "a Canoe reaction build scores Ambassadors and Shepherds" do
    s = GameScenario.new(goals: GOALS, hands: { 0 => "G", 1 => "D" })
    grass = s.empty_hexes("G", 1).first
    tile_hex = s.neighbors(grass).find { |n| s.owner_at(n).nil? && Tiles::Tile::BUILDABLE_TERRAIN.include?(s.terrain_at(n)) }
    s.place_tile("BazaarTile", at: tile_hex, qty: 1)
    s.give_tile(1, "CanoeTile", from: [ 0, 0 ])
    s.build_settlement(at: grass) # empties the location: player 1's Canoe may react
    s.confirm_canoe
    assert_equal 1, s.current_order
    spot = s.buildable_cells.first
    fill_same_terrain_neighbors(s, spot, 0)

    s.build_settlement(at: spot)

    assert_equal 1, s.score_for("ambassadors", 1)
    assert_equal 2, s.score_for("shepherds", 1)
  end
end
