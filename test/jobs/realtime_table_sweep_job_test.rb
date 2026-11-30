require "test_helper"

class RealtimeTableSweepJobTest < ActiveJob::TestCase
  def table(opener)
    Game.create!(state: "waiting", realtime: true).tap { |g| g.add_player(opener) }
  end

  test "never deletes a table, however long the opener has been away" do
    game = table(users(:paula))
    users(:paula).update!(last_seen_at: 1.week.ago, dashboard_seen_at: 1.week.ago)

    RealtimeTableSweepJob.perform_now

    assert Game.exists?(game.id)
  end

  test "stale presence rows are swept" do
    Presence.create!(user: users(:paula), kind: "site", connection_id: "s", last_ping_at: 5.minutes.ago)

    RealtimeTableSweepJob.perform_now

    assert_equal 0, Presence.count
  end
end
