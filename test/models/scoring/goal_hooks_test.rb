require "test_helper"

# Each "every build" goal decides its own rule through a hook and returns an Award; the engine only
# records it. These call the goals directly on a board, with no engine, to pin each rule on its own.
class GoalHooksTest < ActiveSupport::TestCase
  def scenario(*goals) = GameScenario.new(goals: goals, hands: { 0 => "G", 1 => "G" })

  def goal(scenario, klass) = klass.new(scenario.game)

  def build(goal, scenario, hex, terrain: scenario.terrain_at(hex), phase_type: "mandatory")
    goal.on_build(scenario.game_player(0), *hex, terrain:, phase_type:)
  end

  def empty_pair(s)
    a = s.empty_hexes("G", 400).find { |h| s.neighbors(h).any? { |n| s.empty_hexes("G", 400).include?(n) } }
    [ a, s.neighbors(a).find { |n| s.empty_hexes("G", 400).include?(n) } ]
  end

  test "Ambassadors awards 1 next to an opponent and nothing otherwise" do
    s = scenario("ambassadors")
    a, b = empty_pair(s)
    assert_nil build(goal(s, Scoring::Goals::Ambassadors), s, a)
    s.place_settlement(1, at: b)
    award = build(goal(s, Scoring::Goals::Ambassadors), s, a)
    assert_equal 1, award.points
    assert_match(/Ambassadors/, award.message)
  end

  test "Ambassadors ignores your own neighbors" do
    s = scenario("ambassadors")
    a, b = empty_pair(s)
    s.place_settlement(0, at: b)
    assert_nil build(goal(s, Scoring::Goals::Ambassadors), s, a)
  end

  test "Shepherds awards 2 only when no empty hex of the terrain is adjacent" do
    s = scenario("shepherds")
    a, = empty_pair(s)
    assert_nil build(goal(s, Scoring::Goals::Shepherds), s, a)
    s.neighbors(a).each { |n| s.place_settlement(1, at: n) if s.owner_at(n).nil? && s.terrain_at(n) == "G" }
    assert_equal 2, build(goal(s, Scoring::Goals::Shepherds), s, a)&.points
  end

  test "Rovers awards once per section, remembers it, and skips Canoe and Silo" do
    s = scenario("rovers")
    hex = s.empty_hexes("G", 1).first
    rovers = goal(s, Scoring::Goals::Rovers)
    award = build(rovers, s, hex)
    section = hex[0] / 10 * 2 + hex[1] / 10
    assert_equal 1, award.points
    assert_equal({ "rovers" => [ section ] }, award.supply)
    assert_nil build(rovers, s, hex, phase_type: "canoe")
    assert_nil build(rovers, s, hex, phase_type: "silo")
    gp = s.game_player(0)
    gp.update!(supply: gp.supply.merge("rovers" => [ section ]))
    assert_nil build(rovers, s, hex)
  end

  test "Mayors claims a row holding 4 of yours, once, for the first player to get there" do
    s = scenario("mayors")
    row = s.game.board_contents.cells.group_by(&:first).find { |_, c| c.count { |r, cc| s.terrain_at([ r, cc ]) == "G" && s.owner_at([ r, cc ]).nil? } >= 4 }&.first
    skip "no row with 4 free grass hexes" unless row
    mayors = goal(s, Scoring::Goals::Mayors)
    assert_nil mayors.on_row_changed(s.game_player(0), row)
    s.empty_hexes("G", 400).select { |h| h[0] == row }.first(4).each { |h| s.place_settlement(0, at: h) }
    award = mayors.on_row_changed(s.game_player(0), row)
    assert_equal row, award.claim
    assert_equal({ "mayors" => [ row ] }, award.supply)
    gp = s.game_player(1)
    gp.update!(supply: gp.supply.merge("mayors" => [ row ]))
    s.game.game_players.reset
    assert_nil mayors.on_row_changed(s.game_player(0), row)
  end

  test "Families awards 2 for exactly 3 builds in a line, never with Swamp" do
    s = scenario("families")
    families = goal(s, Scoring::Goals::Families)
    gp = s.game_player(0)
    line = [ [ 4, 4 ], [ 4, 5 ], [ 4, 6 ] ]
    assert_equal 2, families.on_mandatory_builds(gp, builds: line, terrain: "G")&.points
    assert_nil families.on_mandatory_builds(gp, builds: line, terrain: "B")
    assert_nil families.on_mandatory_builds(gp, builds: line.first(2), terrain: "G")
    assert_nil families.on_mandatory_builds(gp, builds: line + [ [ 4, 7 ] ], terrain: "G")
    assert_nil families.on_mandatory_builds(gp, builds: [ [ 4, 4 ], [ 4, 5 ], [ 6, 9 ] ], terrain: "G")
  end

  test "the engine no longer holds any goal rule" do
    source = File.read(Rails.root.join("app/services/turn_engine.rb"))
    assert_no_match(/def check_\w+_goal|straight_line\?|include\?\("(ambassadors|shepherds|rovers|mayors|families)"\)/, source)
  end
end
