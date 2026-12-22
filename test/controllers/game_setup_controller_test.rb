require "test_helper"

class GameSetupControllerTest < ActionDispatch::IntegrationTest
  setup { post session_url, params: { email_address: users(:chris).email_address, password: "password" } }

  def preset = @preset ||= GamePreset.create!(name: "Lakeside", boards: [ [ 2, 1 ], [ 5, 0 ], [ 16, 0 ], [ 7, 1 ] ], goals: %w[miners knights workers], tasks: [])

  ALL = %w[nomads crossroads marshlands harvest].freeze
  POOL = GameSetup.offered(ALL)
  CUSTOM = { boards: { "0" => { id: "2", rotated: "1" }, "2" => { id: "0", rotated: "0" } }, goals: [ "miners" ], tasks: [ "road" ],
             pool: POOL.merge("boards" => POOL["boards"] - [ 20 ]) }.freeze
  CUSTOM_SETUP = { "name" => "Custom", "boards" => [ [ 2, 1 ], nil, [ 0, 0 ], nil ], "goals" => [ "miners", nil, nil ], "tasks" => %w[road],
                   "pool" => POOL.merge("boards" => POOL["boards"] - [ 20 ]) }.freeze

  def create(setup, **game) = post(games_url, params: { game: { setup:, options: { expansions: ALL } }.merge(game) })
  def picks = JSON.parse(css_select("form[data-controller=setup]").first["data-setup-picks-value"])
  def save_defaults(**defaults) = users(:chris).update!(preferences: { "game_defaults" => defaults.transform_keys(&:to_s) })

  test "the form starts with everything checked, also under an unchecked expansion" do
    save_defaults(expansions: %w[nomads])
    get new_game_url
    assert_select "input[name='game[setup][pool][boards][]'][checked]", 24
    assert_select "input[name='game[setup][pool][goals][]'][checked]", Game::ALL_GOALS.size
    assert_select "input[name='game[setup][pool][tasks][]'][checked]", Game::TASKS.size
    assert_select "#expansion_harvest [data-kind]:not([disabled])", 0
    assert_select "#expansion_nomads [data-kind][disabled]", 0
    assert_select "#game_options_nomads_sword:not([disabled])"
    assert_equal [ nil ] * 4, picks["boards"]
  end

  test "the saved Temple option shows as the Temple board's checkbox or pick" do
    save_defaults(expansions: %w[marshlands], temple: "never")
    get new_game_url
    assert_select "#pool_boards_16:not([checked])"

    save_defaults(expansions: %w[marshlands], temple: "always")
    get new_game_url
    assert_equal [ 16 ], picks["boards"].compact.map(&:first)
    assert_select "#pool_boards_16[checked]"

    save_defaults(expansions: [], temple: "always")
    get new_game_url
    assert_empty picks["boards"].compact
  end

  test "presets are offered only when there are some" do
    get new_game_url
    assert_select "#setup_preset", 0
    preset
    get new_game_url
    option = css_select("#setup_preset option").last
    assert_equal "Lakeside", option.text
    assert_equal({ "boards" => preset.boards, "goals" => preset.goals, "tasks" => [], "noTasks" => true }, JSON.parse(option["data-picks"]))
  end

  test "an untouched form stores no setup" do
    create({ pool: POOL.merge("boards" => [ "" ] + POOL["boards"]) }, options: { expansions: ALL })
    assert_not Game.last.options.key?("setup")
  end

  test "picks and the pool are stored, and survive a refused submit" do
    create(CUSTOM, name: " Friday  duel ")
    assert_equal CUSTOM_SETUP, Game.last.setup
    assert_equal "Friday duel", Game.last.name

    create(CUSTOM, name: "x" * 41)
    assert_response :unprocessable_content
    assert_custom_form
  end

  test "a pool too small for a game is refused" do
    assert_no_difference("Game.count") { create({ pool: POOL.merge("boards" => [ 0, 1, 2 ]) }, name: "Duel") }
    assert_response :unprocessable_content
    assert_match "Pick 1 more board", response.body
    assert_select "#game_name[value=Duel]"
    assert_select "input[name='game[setup][pool][boards][]'][checked]", 3
  end

  test "a refused form keeps the checks of an expansion that is off" do
    create(CUSTOM.merge(unchecked: { boards: [ "17" ], goals: [ "scouts" ] }), name: "x" * 41, options: { expansions: %w[harvest], nomads_sword: "0" })
    assert_select "#pool_boards_17:not([checked])[disabled]"
    assert_select "#pool_goals_scouts:not([checked])"
    assert_select "#pool_boards_20:not([checked]):not([disabled])"
    assert_select "#pool_boards_16[checked]"
    assert_select "#game_options_nomads_sword:not([checked])"
  end

  test "the Sword choice counts for a Nomads board picked with Nomads off" do
    create({ pool: POOL, boards: { "0" => { id: "9" } } }, options: { expansions: [], nomads_sword: "0" })
    assert_equal false, Game.last.options["nomads_sword"]
    create({ pool: POOL }, options: { expansions: [], nomads_sword: "0" })
    assert_not Game.last.options.key?("nomads_sword")
  end

  test "rematch keeps the setup but not the name" do
    games(:game2player).update!(name: "Old", options: { "expansions" => ALL, "setup" => CUSTOM_SETUP })
    get new_game_url(rematch: games(:game2player).id)
    assert_custom_form
    assert_select "#game_name[value]", 0
  end

  test "rematch understands a setup from before pools" do
    old = { "name" => "Custom", "boards" => [ [ 5, 1 ], nil, nil, nil ], "goals" => [ nil ] * 3, "tasks" => %w[road random] }
    games(:game2player).update!(options: { "expansions" => %w[crossroads], "setup" => old })
    get new_game_url(rematch: games(:game2player).id)
    assert_equal({ "boards" => old["boards"], "goals" => [], "tasks" => %w[road], "noTasks" => false }, picks)
  end

  test "the preview draws one board either way up, saving nothing" do
    assert_no_difference(%w[Game.count Move.count]) { get preview_games_url, params: { board: 0 } }
    assert_response :success
    assert_select ".quadrant .hex", 100
    assert_select ".tile-container.farm", 2
    upright = response.body
    get preview_games_url, params: { board: 0, rotated: 1 }
    assert_not_equal upright, response.body
  end

  test "the preview knows only the game's boards" do
    [ {}, { board: "x" }, { board: 24 }, { board: -1 }, { board: { a: 1 } } ].each do |params|
      get preview_games_url, params: params
      assert_response :not_found
    end
  end

  test "an opponent sees the name and setup before joining, escaped" do
    game = Game.new(state: "waiting", name: "<b>Duel</b>", options: { "expansions" => ALL, "setup" => CUSTOM_SETUP })
    game.add_player(users(:paula))
    game.save!
    get dashboard_url
    assert_match "Game #{game.id} “&lt;b&gt;Duel&lt;/b&gt;”", response.body
    assert_match "Setup: Custom", response.body
    get game_url(game)
    assert_select "h2", text: "<b>Duel</b>"
    assert_select ".board-preview .random-quadrant", text: "?", count: 2
    assert_match "Left out of the random picks: board 20: Bazaar / Water Mill.", response.body
    post join_game_url(game)
    follow_redirect!
    assert_select "#log h2", text: "<b>Duel</b>"
  end

  test "profile defaults ignore a setup" do
    patch game_defaults_profile_url, params: { game: { setup: CUSTOM, options: { expansions: %w[nomads] } } }, as: :turbo_stream
    assert_not users(:chris).reload.preferences["game_defaults"].key?("setup")
  end

  private

  def assert_custom_form
    assert_equal CUSTOM_SETUP["boards"], picks["boards"]
    assert_equal %w[miners], picks["goals"]
    assert_equal %w[road], picks["tasks"]
    assert_select "#pool_boards_20:not([checked])"
    assert_select "#pool_boards_21[checked]"
  end
end
