require "test_helper"

# A move is not a build, but every settlement move (Paddock jump, Resettlement step) runs the same
# aftermath: leaving a location hex forfeits its tile, arriving next to one picks it up.
class SettlementMoveEffectsScenarioTest < ActiveSupport::TestCase
  START = [ 5, 6 ].freeze

  MOVERS = {
    paddock:       { tile: "PaddockTile",       action: :paddock,       dest: [ 5, 8 ] },
    resettlement:  { tile: "ResettlementTile",  action: :resettlement,  dest: [ 5, 7 ] }
  }.freeze

  def start_move(cfg)
    s = GameScenario.new(hands: { 0 => "G", 1 => "D" })
    s.place_settlement(0, at: START)
    s.give_tile(0, cfg[:tile], from: [ 0, 0 ])
    s.activate_tile(cfg[:action])
    s.select_settlement(at: START)
    s
  end

  MOVERS.each do |name, cfg|
    test "#{name}: moving away from a location hex forfeits its tile" do
      s = GameScenario.new(hands: { 0 => "G", 1 => "D" })
      dest_neighbors = s.neighbors(cfg[:dest]) + [ cfg[:dest] ]
      source = s.neighbors(START).find { |n| !dest_neighbors.include?(n) }
      s.place_settlement(0, at: START)
      s.give_tile(0, "FarmTile", from: source)
      s.give_tile(0, cfg[:tile], from: [ 0, 0 ])
      s.activate_tile(cfg[:action])
      s.select_settlement(at: START)

      s.move_step(to: cfg[:dest])

      assert_not s.holds_tile?(0, klass: "FarmTile")
    end

    test "#{name}: moving next to a location hex picks up its tile" do
      s = start_move(cfg)
      start_neighbors = s.neighbors(START) + [ START ]
      hex = s.neighbors(cfg[:dest]).find { |n| !start_neighbors.include?(n) && s.owner_at(n).nil? }
      s.place_tile("OasisTile", at: hex, qty: 2)

      s.move_step(to: cfg[:dest])

      assert s.holds_tile?(0, klass: "OasisTile", from: hex)
    end
  end
end
