require "test_helper"

class GameOptionsTest < ActiveSupport::TestCase
  RUNS = 30
  BASE_BOARDS = (0..7).to_a
  NOMAD_BOARDS = (8..11).to_a
  CROSSROADS_BOARDS = (12..15).to_a
  MARSHLANDS_BOARDS = (16..19).to_a
  HARVEST_BOARDS = (20..23).to_a

  BASE_GOALS = %w[citizens discoverers farmers fishermen hermits knights merchants miners workers].freeze
  NOMAD_GOALS = %w[families shepherds ambassadors].freeze
  GOAL_RUNS = 60

  def started_game(options, start_options = {})
    game = Game.create!(state: "waiting", options:)
    game.add_player(users(:chris))
    game.add_player(users(:paula))
    game.start(true, start_options)
    game
  end

  def boards_over_runs(options)
    Array.new(RUNS) { started_game(options).boards.map(&:first) }
  end

  test "options_label adds the chosen decree when there is one" do
    assert_equal "Expansions: None", Game.new(options: {}).options_label
    assert_equal "Expansions: None · Decree: Native Soil", Game.new(options: { "decree" => "native_soil" }).options_label
    assert_equal "Expansions: Crossroads", Game.new(options: { "expansions" => %w[crossroads], "decree" => "bogus" }).options_label
    assert_equal "Expansions: None · Decree: Random", Game.new(options: { "decree" => "random" }).options_label
    assert_equal "Expansions: None · Decree: Sometimes (50%)", Game.new(options: { "decree" => "sometimes" }).options_label
    assert_equal "Expansions: None · Decree: Usually (80%)", Game.new(options: { "decree" => "usually" }).options_label
  end

  test "expansions_label lists included expansions or None" do
    assert_equal "Expansions: Crossroads, Harvest", Game.new(options: { "expansions" => %w[harvest crossroads] }).expansions_label
    assert_equal "Expansions: Nomads (Maybe Sword)", Game.new(options: { "expansions" => %w[nomads] }).expansions_label
    assert_equal "Expansions: Nomads (No Sword)", Game.new(options: { "expansions" => %w[nomads], "nomads_sword" => false }).expansions_label
    assert_equal "Expansions: Marshlands (Temple Allowed)", Game.new(options: { "expansions" => %w[marshlands] }).expansions_label
    assert_equal "Expansions: Marshlands (Temple Never)", Game.new(options: { "expansions" => %w[marshlands], "temple" => "never" }).expansions_label
    assert_equal "Expansions: None", Game.new(options: {}).expansions_label
  end

  test "base game only uses boards 0-7" do
    boards_over_runs({}).each do |ids|
      assert_empty ids - BASE_BOARDS, "unexpected boards #{ids.inspect}"
    end
  end

  test "nomads adds boards 8-11 to the pool, and only those" do
    ids = boards_over_runs({ "expansions" => %w[nomads] }).flatten.uniq
    assert_empty ids - BASE_BOARDS - NOMAD_BOARDS
    assert_equal NOMAD_BOARDS, (ids & NOMAD_BOARDS).sort
  end

  test "crossroads adds boards 12-15 to the pool, and only those" do
    ids = boards_over_runs({ "expansions" => %w[crossroads] }).flatten.uniq
    assert_empty ids - BASE_BOARDS - CROSSROADS_BOARDS
    assert_equal CROSSROADS_BOARDS, (ids & CROSSROADS_BOARDS).sort
  end

  test "marshlands adds boards 16-19 to the pool, and only those" do
    ids = boards_over_runs({ "expansions" => %w[marshlands] }).flatten.uniq
    assert_empty ids - BASE_BOARDS - MARSHLANDS_BOARDS
    assert_equal MARSHLANDS_BOARDS, (ids & MARSHLANDS_BOARDS).sort
  end

  test "harvest adds boards 20-23 to the pool, and only those" do
    ids = boards_over_runs({ "expansions" => %w[harvest] }).flatten.uniq
    assert_empty ids - BASE_BOARDS - HARVEST_BOARDS
    assert_equal HARVEST_BOARDS, (ids & HARVEST_BOARDS).sort
  end

  test "a game with a Palace on its board always lists the Palaces goal" do
    games = Array.new(RUNS) { started_game({ "expansions" => %w[marshlands] }, include_boards: MARSHLANDS_BOARDS.first(1)) }
    assert games.all? { |g| g.goals.include?("palaces") }
  end

  def goals_over_runs(options)
    Array.new(GOAL_RUNS) { started_game(options).goals - %w[castles palaces] }.flatten.uniq
  end

  test "base game goals exclude families, shepherds and ambassadors" do
    assert_empty goals_over_runs({}) - BASE_GOALS
  end

  test "nomads adds families, shepherds and ambassadors to the goal pool" do
    goals = goals_over_runs({ "expansions" => %w[nomads] })
    assert_empty goals - BASE_GOALS - NOMAD_GOALS
    assert_equal NOMAD_GOALS.sort, (goals & NOMAD_GOALS).sort
  end

  test "crossroads does not change the goal pool" do
    assert_empty goals_over_runs({ "expansions" => %w[crossroads] }) - BASE_GOALS
  end

  test "marshlands adds its six goals to the goal pool" do
    marshlands = Game::MARSHLANDS_GOALS
    goals = goals_over_runs({ "expansions" => %w[marshlands] })
    assert_empty goals - BASE_GOALS - marshlands
    assert_equal marshlands.sort, (goals & marshlands).sort
  end

  test "harvest adds its goals to the goal pool" do
    goals = goals_over_runs({ "expansions" => %w[harvest] })
    assert_empty goals - BASE_GOALS - Game::HARVEST_GOALS
    assert_equal Game::HARVEST_GOALS.sort, (goals & Game::HARVEST_GOALS).sort
  end

  def nomad_tiles_over_runs(options)
    Array.new(RUNS) do
      game = started_game(options, include_boards: NOMAD_BOARDS)
      game.moves.find_by(action: "populate_boards").payload["tiles"].map { |t| t["klass"] }
    end.flatten
  end

  test "nomads with sword on can place Sword tiles" do
    tiles = nomad_tiles_over_runs({ "expansions" => %w[nomads], "nomads_sword" => true })
    assert_includes tiles, "SwordTile"
  end

  test "nomads with sword off never places Sword tiles" do
    tiles = nomad_tiles_over_runs({ "expansions" => %w[nomads], "nomads_sword" => false })
    assert_includes tiles, "TreasureTile" # other nomad tiles still placed
    assert_not_includes tiles, "SwordTile"
  end

  test "a game with a Harvest board grants every player the Farmland tile" do
    game = started_game({ "expansions" => %w[harvest] }, include_boards: HARVEST_BOARDS.first(1))
    game.game_players.each { |gp| assert_equal %w[MandatoryTile FarmlandTile], gp.tiles.map { |t| t["klass"] } }
  end

  test "a game with no Harvest board does not grant the Farmland tile" do
    game = started_game({ "expansions" => %w[nomads] })
    game.game_players.each { |gp| assert_equal %w[MandatoryTile], gp.tiles.map { |t| t["klass"] } }
  end

  test "untimed means no clock and not Real Time" do
    assert Game.new.untimed?
    assert_not Game.new(speed: "blitz").untimed?
    assert_not Game.new(realtime: true).untimed?
  end
end
