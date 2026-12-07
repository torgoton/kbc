require "test_helper"

# == Schema Information
#
# Table name: push_subscriptions
#
#  id         :bigint           not null, primary key
#  auth       :string           not null
#  endpoint   :string           not null
#  events     :jsonb            not null
#  p256dh     :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  session_id :bigint           not null
#
# Indexes
#
#  index_push_subscriptions_on_endpoint    (endpoint) UNIQUE
#  index_push_subscriptions_on_session_id  (session_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (session_id => sessions.id) ON DELETE => cascade
#
class PushSubscriptionTest < ActiveSupport::TestCase
  test "only real push services are accepted" do
    session = users(:chris).sessions.create!
    sub = PushSubscription.new(session:, endpoint: "https://fcm.googleapis.com/fcm/send/abc", p256dh: "k", auth: "a")
    assert sub.valid?
    [ "http://fcm.googleapis.com/x", "https://localhost/x", "https://evil.example/x",
      "https://fcm.googleapis.com.evil.example/x", "https://evilpush.apple.com/x", "not a url", "" ].each do |bad|
      sub.endpoint = bad
      assert_not sub.valid?, bad
    end
    sub.endpoint = "https://updates.push.services.mozilla.com/wpush/v2/abc"
    assert sub.valid?
  end
end
