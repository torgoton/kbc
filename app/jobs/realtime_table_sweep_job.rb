# Runs every minute (config/recurring.yml). Drops dead presence rows (crashed
# browsers, deploys) and announces anyone who thereby went offline / left the
# dashboard. Real-time tables themselves are never deleted.
class RealtimeTableSweepJob < ApplicationJob
  queue_as :default

  def perform
    Presence.sweep!.each do |user_id, kind|
      user = User.find_by(id: user_id)
      PresenceBroadcaster.broadcast(user, kind) if user && !Presence.online?(user_id, kind)
    end
  end
end
