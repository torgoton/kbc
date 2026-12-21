require "test_helper"

class GameSetupTest < ActiveSupport::TestCase
  BOARDS = [ [ 2, 1 ], [ 5, 0 ], [ 16, 0 ], [ 12, 1 ] ].freeze

  def clean(**parts) = GameSetup.clean(name: "Custom", **parts)

  def started(options)
    game = Game.create!(state: "waiting", options:)
    game.add_player(users(:chris))
    game.add_player(users(:paula))
    assert game.start
    game
  end

  def started_with(parts = {}, options = {}) = started(options.merge("setup" => clean(**parts)))

  test "clean pads missing parts with random slots and standard tasks" do
    assert_equal({ "name" => "Custom", "boards" => [ nil ] * 4, "goals" => [ nil ] * 3, "tasks" => nil }, clean)
  end

  test "clean keeps valid picks and turns junk and repeats into random slots" do
    setup = clean(boards: [ [ "2", "1" ], [ 2, 0 ], [ 24, 0 ], [ "x", 7 ], [ 3, 0 ] ],
                  goals: %w[miners miners castles knights], tasks: %w[road bogus road random fortress advance])
    assert_equal [ [ 2, 1 ], nil, nil, nil ], setup["boards"]
    assert_equal [ "miners", nil, nil ], setup["goals"]
    assert_equal %w[road random random fortress], setup["tasks"]
  end

  test "clean survives data of the wrong type" do
    [ "junk", 7, { "a" => 1 }, [ 99, "a", {}, [] ] ].each do |junk|
      setup = clean(boards: junk, goals: junk, tasks: junk)
      assert_equal [ nil ] * 4, setup["boards"]
      assert_equal [ nil ] * 3, setup["goals"]
      assert_equal [], setup["tasks"]
    end
  end

  test "a preset gives its setup, and refuses data that isn't usable" do
    preset = GamePreset.create!(name: "Lakeside", boards: BOARDS, goals: %w[miners knights workers], tasks: [])
    assert_equal({ "name" => "Lakeside", "boards" => BOARDS, "goals" => %w[miners knights workers], "tasks" => [] }, preset.setup)
    assert GamePreset.new(name: "Only a name").valid?

    assert_not GamePreset.new(name: "Lakeside").valid?
    assert_not GamePreset.new(name: "").valid?
    assert_not GamePreset.new(name: "custom").valid?
    typo = GamePreset.new(name: "Typo", boards: [ [ 2, 0 ], [ 2, 0 ] ], goals: %w[minors], tasks: %w[raod])
    assert_not typo.valid?
    assert_equal %i[boards goals tasks], typo.errors.attribute_names.sort
  end

  test "a fully chosen setup is played exactly, whatever expansions are checked" do
    game = started_with({ boards: BOARDS, goals: %w[scouts mayors miners], tasks: %w[road fortress] })
    assert_equal BOARDS, game.reload.boards
    assert_equal %w[mayors miners scouts], (game.goals - %w[castles palaces capitol]).sort
    assert_includes game.goals, "castles"
    assert_includes game.goals, "palaces"
    assert_equal %w[road fortress], game.tasks
    assert game.removed_terrain, "Scouts takes a terrain out of the deck"
  end

  test "random slots draw from the checked expansions, never repeating a pick" do
    20.times do
      game = started_with({ boards: [ nil, [ 20, 1 ], nil, [ 3, 0 ] ], goals: [ "miners", nil, nil ] }, "expansions" => %w[nomads])
      assert_equal [ [ 20, 1 ], [ 3, 0 ] ], game.boards.values_at(1, 3)
      drawn = game.boards.values_at(0, 2).map(&:first)
      assert_empty drawn - (Game::BASE_BOARD_IDS + Game::NOMAD_BOARD_IDS)
      assert_equal 4, game.boards.map(&:first).uniq.size
      goals = game.goals - %w[castles palaces capitol]
      assert_equal 3, goals.uniq.size
      assert_includes goals, "miners"
      assert_empty goals - (Game::BASE_GOALS + Game::NOMAD_GOALS)
    end
  end

  test "Temple Always takes a random quadrant, and gives way when there is none" do
    options = { "expansions" => %w[marshlands], "temple" => "always" }
    one_open = started_with({ boards: [ [ 0, 0 ], [ 1, 0 ], [ 2, 0 ], nil ] }, options)
    assert_equal Game::TEMPLE_BOARD_ID, one_open.boards.last.first
    full = [ [ 0, 0 ], [ 1, 0 ], [ 2, 0 ], [ 3, 0 ] ]
    assert_equal full, started_with({ boards: full }, options).boards
  end

  test "tasks are standard, none, or the chosen ones plus random ones" do
    crossroads = [ [ 12, 0 ], [ 13, 0 ], [ 0, 0 ], [ 1, 0 ] ]
    assert_equal 2, started_with({ boards: crossroads }).tasks.size
    assert_equal [], started_with({ boards: crossroads, tasks: [] }).tasks
    mixed = started_with({ boards: BOARDS, tasks: %w[random road random random] }).tasks
    assert_includes mixed, "road"
    assert_equal 4, mixed.uniq.size
    assert_empty mixed - Game::TASKS
  end

  test "labels name the setup" do
    game = started_with({ boards: BOARDS }, "expansions" => %w[harvest], "decree" => "ferry")
    assert_equal "Setup: Custom · Random picks: Harvest · Decree: Ferry", game.options_label
    assert game.setup_label.start_with?("Setup: Custom · Tiles: ")
  end

  test "a game's name is tidied, optional and limited" do
    assert_equal "Friday duel", Game.new(name: "  Friday \n duel ").name
    assert_nil Game.new(name: " ").name
    assert_not Game.new(state: "waiting", name: "x" * 41).valid?
    assert_equal "Game 12", Game.new(id: 12).title
    assert_equal "Game 12 “Friday duel”", Game.new(id: 12, name: "Friday duel").title
  end

  test "the preview has the chosen boards with their location tiles, and gaps for random ones" do
    game = Game.preview(clean(boards: [ [ 0, 1 ], nil, nil, [ 8, 0 ] ]))
    assert_equal [ 0, nil, nil, 8 ], game.board.map.map { |s| s&.id }
    farm = Boards::BoardSection.new(0, 1).location_hexes.first
    assert_kind_of Tiles::Location::FarmTile, game.board.content_at(farm[:r], farm[:c])
    assert game.board.content.values.none?(Tiles::Nomad::OutpostTile)
    assert_equal 0, Move.where(game_id: nil).count
  end

  test "board labels give the number and locations" do
    assert_equal "0: Farm", Boards::BoardSection.label(0)
    assert_equal "12: Lighthouse / Foresters Lodge", Boards::BoardSection.label(12)
  end
end
