require "test_helper"

class GameCopyControllerTest < ActionDispatch::IntegrationTest
  setup do
    post session_url, params: { email_address: users(:chris).email_address, password: "password" }
    @source = Game.new(state: "waiting", options: { "decree" => "caves" })
    @source.add_player(users(:paula)) # not chris's game: anyone who can view may copy
    @source.add_player(users(:jules))
    @source.save!
    @source.start
    @source.update_columns(state: "completed")
  end

  test "the ended game's page offers it, outside the dialog" do
    get game_url(@source)
    assert_select "form[action=?] button", copy_game_path(@source), text: "Play this setup again"
    assert_select "#end-game-modal form[action=?]", copy_game_path(@source), 0
  end

  test "the confirm page shows the setup and creates nothing" do
    assert_no_difference("Game.count") { get copy_game_url(@source) }
    assert_select ".board-preview .quadrant", 4
    assert_select ".cave-icon", @source.cave_hexes.size
    @source.goals.each { |goal| assert_select "li strong", goal.titleize }
    assert_select "select[name='game[invited_user_id]'] option[selected]:not([value=''])", 0
    assert_select "input[type=submit][value='Open table']"
  end

  test "Open table makes a waiting copy, whose table page shows the map" do
    assert_difference("Game.count") { post copy_game_url(@source), params: { game: { name: "Again", speed: "" } } }
    table = Game.last
    assert_equal [ "waiting", "Again", @source.id ], [ table.state, table.name, table.copied["of"] ]
    assert_equal [ users(:chris) ], table.players.to_a
    get game_url(table)
    assert_select ".board-preview .quadrant", 4
    assert_match "Copy of Game #{@source.id}", response.body
  end

  test "unfinished, missing and incomplete sources are refused" do
    @source.update_columns(state: "playing")
    assert_no_difference("Game.count") do
      [ @source.id, 0 ].each do |id|
        get copy_game_url(id)
        assert_redirected_to dashboard_path
        post copy_game_url(id), params: { game: { speed: "" } }
        assert_redirected_to dashboard_path
      end
    end
    get game_url(@source)
    assert_select "form[action=?]", copy_game_path(@source), 0
  end

  test "a refused submit stays on the confirm page" do
    User::REALTIME_TABLE_LIMIT.times do
      post copy_game_url(@source), params: { game: { speed: "realtime" } }
    end
    assert_no_difference("Game.count") { post copy_game_url(@source), params: { game: { speed: "realtime" } } }
    assert_response :unprocessable_content
    assert_select "input[type=submit][value='Open table']"
  end
end
