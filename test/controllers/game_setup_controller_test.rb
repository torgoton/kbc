require "test_helper"

class GameSetupControllerTest < ActionDispatch::IntegrationTest
  setup { post session_url, params: { email_address: users(:chris).email_address, password: "password" } }

  def preset = @preset ||= GamePreset.create!(name: "Lakeside", boards: [ [ 2, 1 ], [ 5, 0 ], [ 16, 0 ], [ 7, 1 ] ], goals: %w[miners knights workers], tasks: [])

  CUSTOM = { choice: "custom", boards: { "0" => { id: "2", rotated: "1" }, "1" => { id: "" }, "2" => { id: "0" }, "3" => { id: "" } },
             goals: [ "miners", "", "" ], task_mode: "choose", tasks: [ "road", "random", "", "" ] }.freeze
  CUSTOM_SETUP = { "name" => "Custom", "boards" => [ [ 2, 1 ], nil, [ 0, 0 ], nil ], "goals" => [ "miners", nil, nil ], "tasks" => %w[road random] }.freeze

  test "the form offers Random, the presets, then Custom" do
    preset
    get new_game_url
    assert_equal %w[Random Lakeside Custom], css_select("#game_setup_choice option").map(&:text)
    assert_select "#game_setup_choice option[selected]", 0
    assert_select "fieldset.setup-custom[hidden][disabled]"
    assert_select "#game_setup_board_0 option", 25
    assert_select ".board-preview", 0
  end

  test "Random stores no setup" do
    post games_url, params: { game: { setup: { choice: "" }, options: { expansions: %w[harvest] } } }
    assert_equal({ "expansions" => %w[harvest] }, Game.last.options)
  end

  test "a preset is copied onto the table" do
    post games_url, params: { game: { setup: { choice: preset.id } } }
    copied = preset.setup
    preset.update!(goals: [])
    assert_equal copied, Game.last.setup
  end

  test "a preset that is gone re-shows the form instead of opening a random game" do
    assert_no_difference("Game.count") { post games_url, params: { game: { name: "Duel", setup: { choice: "0" } } } }
    assert_response :unprocessable_content
    assert_match "That setup is no longer available", response.body
    assert_select "#game_name[value=Duel]"
  end

  test "a custom setup is stored, and survives a refused submit" do
    post games_url, params: { game: { name: " Friday  duel ", setup: CUSTOM } }
    assert_equal CUSTOM_SETUP, Game.last.setup
    assert_equal "Friday duel", Game.last.name

    post games_url, params: { game: { name: "x" * 41, setup: CUSTOM } }
    assert_response :unprocessable_content
    assert_custom_form
  end

  test "rematch keeps the setup but not the name" do
    games(:game2player).update!(name: "Old", options: { "setup" => CUSTOM_SETUP })
    get new_game_url(rematch: games(:game2player).id)
    assert_custom_form
    assert_select "#game_name[value]", 0
  end

  test "the preview draws chosen boards and marks random ones, saving nothing" do
    assert_no_difference(%w[Game.count Move.count]) { get preview_games_url, params: { game: { setup: CUSTOM } } }
    assert_response :success
    assert_select "turbo-frame#setup_preview .board-preview .quadrant", 4
    assert_select ".random-quadrant", 2
    assert_select ".tile-container.farm", 2
    assert_select "li", text: "2 random"
    assert_select "li strong", text: "Road"
  end

  test "the preview handles presets, Random and junk" do
    get preview_games_url, params: { game: { setup: { choice: preset.id } } }
    assert_select ".random-quadrant", 0
    [ {}, { game: { setup: { choice: "" } } }, { game: { setup: { choice: { a: 1 } } } } ].each do |params|
      get preview_games_url, params: params
      assert_response :success
      assert_select ".board-preview", 0
    end
    get preview_games_url, params: { game: { setup: { choice: "custom", boards: [ "1" ], goals: "x", tasks: { a: 1 } } } }
    assert_select ".random-quadrant", 4
  end

  test "an opponent sees the name and setup before joining, escaped" do
    game = Game.new(state: "waiting", name: "<b>Duel</b>", options: { "setup" => CUSTOM_SETUP })
    game.add_player(users(:paula))
    game.save!
    get dashboard_url
    assert_match "Game #{game.id} “&lt;b&gt;Duel&lt;/b&gt;”", response.body
    assert_match "Setup: Custom", response.body
    get game_url(game)
    assert_select "h2", text: "<b>Duel</b>"
    assert_select ".board-preview"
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
    assert_select "#game_setup_choice option[selected]", text: "Custom"
    assert_select "fieldset.setup-custom:not([hidden]):not([disabled])"
    assert_select "#game_setup_board_0 option[selected][value='2']"
    assert_select "#game_setup_rotated_0[checked]"
    assert_select "#game_setup_goal_0 option[selected][value=miners]"
    assert_select "#game_setup_task_1 option[selected][value=random]"
    assert_select ".board-preview"
  end
end
