require "test_helper"

class AdminDashboardTest < ActionDispatch::IntegrationTest
  setup do
    Move.delete_all
    Game.update_all(state: "completed")
    post session_url, params: { email_address: users(:chris).email_address, password: "password" }
    @player = GamePlayer.first
    @game = @player.game
  end

  def move(at:, deliberate: true, action: "build")
    Move.create!(game: @game, game_player: (@player if deliberate), deliberate: deliberate,
                 action: action, created_at: at, updated_at: at)
  end

  test "renders with no moves" do
    get admin_url
    assert_response :success
    assert_select "#admin-last-move", /No moves yet/
    assert_select "#admin-moves-chart .bar", 0
  end

  test "shows counts, last player move and a gapless chart" do
    travel_to Time.utc(2026, 12, 23, 12) do
      @game.update!(state: "playing")
      move at: 5.days.ago
      move at: 1.minute.ago, deliberate: false, action: "end_turn"

      get admin_url

      assert_select "#admin-games-in-progress", /1/
      assert_select "#admin-last-move", /##{@game.id}.*#{@player.player.handle}.*5 days ago/m
      assert_select "#admin-last-move time[data-controller=local-time][datetime=?]", 5.days.ago.iso8601
      assert_select "#admin-moves-chart .bar", 6
      assert_select "#admin-moves-chart .bar[title=?]", "2026-12-18: 1"
      assert_select "#admin-moves-chart .bar[title=?]", "2026-12-23: 0"
      assert_select "#admin-stalled-games", /##{@game.id}/
      # Newest first: the reversed flex row then opens on the latest days.
      assert_equal "2026-12-23: 0", css_select("#admin-moves-chart .bar").first["title"]
      assert_select "#admin-moves-chart .bar.some", 1
      assert_select "#admin-moves-chart .bar.some[title=?]", "2026-12-18: 1"
    end
  end

  test "lobby entries are not moves" do
    move at: 2.days.ago
    %w[open_table game_options join_table].each { |action| move at: 1.minute.ago, action: action }
    get admin_url
    assert_select "#admin-last-move", /2 days ago/
    assert_select "#admin-moves-chart .bar[title$=?]", ": 1", 1
    assert_select "#admin-moves-chart .bar[title$=?]", ": 3", 0
  end

  test "a game started recently is not stalled" do
    @game.update!(state: "playing", created_at: 10.days.ago)
    move at: 1.hour.ago, deliberate: false, action: "start_game"
    get admin_url
    assert_select "#admin-stalled-games", /None/
  end

  test "counts failed jobs and users awaiting approval" do
    job = SolidQueue::Job.create!(queue_name: "default", class_name: "X")
    SolidQueue::FailedExecution.create!(job: job, error: "boom")
    get admin_url
    assert_select "#admin-failed-jobs", /1/
    assert_select "#admin-pending-users", /#{User.where(approved: [ false, nil ]).count}/
  end
end
