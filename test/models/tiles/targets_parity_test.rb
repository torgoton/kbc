require "test_helper"

# Pins where every tile may build or move, and what a player may build on, for a spread of hands
# and board states, so the board queries and the playable-terrains rule can be reworked without
# changing a single answer. The expected answers are in test/fixtures/files/tile_targets.json;
# regenerate them only for a deliberate rule change: REGEN=1 bin/rails test <this file>.
class TileTargetsParityTest < ActiveSupport::TestCase
  GOLDEN = Rails.root.join("test/fixtures/files/tile_targets.json")
  TILES = Dir[Rails.root.join("app/models/tiles/**/*_tile.rb")].map do |file|
    file.sub(%r{.*/app/models/}, "").delete_suffix(".rb").camelize.constantize
  end.select { |klass| klass < Tiles::Tile && klass != Tiles::Nomad::DonationTile }.sort_by(&:name).freeze

  HANDS = { "none" => nil, "G" => "G", "F" => "F", "D" => "D", "T" => "T", "W" => "W" }.freeze

  # A board with each player's pieces on a spread of terrains, a warrior to block hexes, and a ship.
  def populated
    scenario = GameScenario.new(hands: { 0 => "G", 1 => "F" })
    %w[G F D T C H B].each_with_index do |terrain, i|
      spots = scenario.empty_hexes(terrain, 6)
      scenario.place_settlement(0, at: spots[0]) if spots[0]
      scenario.place_settlement(1, at: spots[3]) if spots[3]
      scenario.place_warrior(1, at: spots[5]) if i == 0 && spots[5]
    end
    scenario.place_ship(0, at: scenario.empty_hexes("W", 1).first) if scenario.empty_hexes("W", 1).any?
    scenario
  end

  def call(method, **given)
    accepted = method.parameters.map(&:last)
    method.call(**given.slice(*accepted))
  end

  def targets_for(tile, scenario)
    board = scenario.game.reload.tap { |g| g.board = nil; g.instantiate }.board_contents
    from = board.settlements_for(0).first
    results = {}
    HANDS.each do |name, hand|
      args = { board_contents: board, player_order: 0, hand:, budget: 4 }
      results["#{name}"] = call(tile.method(:valid_destinations), **args).sort
      results["#{name} from #{from.inspect}"] =
        call(tile.method(:valid_destinations), **args, from_row: from[0], from_col: from[1]).sort
      results["#{name} selectable"] = call(tile.method(:selectable_settlements), **args.except(:from_row)).sort
    end
    results
  end

  # What the engine offers the current player for a tile or the mandatory build, by hand and decree.
  def offers(scenario, hand:, decree: nil, tile: nil, outpost: false, chosen: nil)
    game = scenario.game
    game.update!(decree:)
    scenario.game_player(0).update!(hand:, tiles: tile ? [ { "klass" => tile, "from" => "[0, 0]", "used" => false } ] : [])
    result = {}
    begin
      if tile
        scenario.activate_tile(tile.delete_suffix("Tile").downcase.to_sym)
      elsif chosen
        game.update!(current_action: { "type" => "mandatory", "chosen_terrain" => chosen })
      end
      game.update!(current_action: game.current_action.merge("outpost_active" => true)) if outpost
      game.reload.board = nil
      result["cells"] = scenario.buildable_cells.map(&:to_a).sort
      result["state"] = scenario.turn_state.gsub(/scenario-\d+-p(\d)/, 'P\1') # handles are generated
    rescue GameScenario::IllegalMove, ArgumentError => e
      result["refused"] = e.message
    end
    result
  end

  def compute
    scenario = populated
    out = { "tiles" => {}, "offers" => {} }
    TILES.each { |tile| out["tiles"][tile.name] = targets_for(tile.new(2), scenario) }

    hands = { "one card" => [ "G" ], "two cards" => [ "G", "F" ], "same twice" => [ "D", "D" ] }
    decrees = { "no decree" => nil, "native soil" => { "name" => "native_soil", "terrain" => "T" } }
    hands.each do |hand_name, hand|
      decrees.each do |decree_name, decree|
        key = "#{hand_name}, #{decree_name}"
        out["offers"]["#{key}: mandatory"] = offers(populated, hand:, decree:)
        out["offers"]["#{key}: mandatory, locked on #{hand.first}"] = offers(populated, hand:, decree:, chosen: hand.first)
        out["offers"]["#{key}: mandatory, outpost"] = offers(populated, hand:, decree:, outpost: true)
        %w[OracleTile FarmTile PaddockTile TavernTile BarnTile ResettlementTile].each do |tile|
          out["offers"]["#{key}: #{tile}"] = offers(populated, hand:, decree:, tile:)
        end
      end
    end
    out
  end

  test "every tile and every hand gets the same targets as the recorded ones" do
    got = JSON.parse(JSON.generate(compute))
    if ENV["REGEN"]
      File.write(GOLDEN, JSON.pretty_generate(got) + "\n")
      skip "regenerated #{GOLDEN}"
    end
    want = JSON.parse(File.read(GOLDEN))
    assert_equal want["tiles"].keys.sort, got["tiles"].keys.sort, "tile classes changed"
    want["tiles"].each { |tile, expected| assert_equal expected, got["tiles"][tile], tile }
    want["offers"].each { |name, expected| assert_equal expected, got["offers"][name], name }
  end

  test "the recorded cases are not all empty" do
    want = JSON.parse(File.read(GOLDEN))
    assert_operator want["tiles"].values.flat_map(&:values).count { |cells| cells.any? }, :>, 100
    assert_operator want["offers"].values.count { |o| o["cells"]&.any? }, :>, 20
  end
end
