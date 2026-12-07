require "test_helper"

class PushSenderTest < ActiveSupport::TestCase
  include NotificationHelpers

  class FakeClient
    attr_reader :sent
    def initialize(error = nil) = (@error, @sent = error, [])

    def payload_send(**args)
      raise @error if @error
      @sent << args
    end
  end

  setup do
    @env = ENV.to_h.slice("VAPID_PUBLIC_KEY", "VAPID_PRIVATE_KEY")
    ENV["VAPID_PUBLIC_KEY"] = "public"
    ENV["VAPID_PRIVATE_KEY"] = "private"
    @subscription = subscribe(users(:chris), "chat")
  end

  teardown do
    %w[VAPID_PUBLIC_KEY VAPID_PRIVATE_KEY].each { |key| ENV[key] = @env[key] }
  end

  def with_client(client)
    original = PushSender.client
    PushSender.client = client
    yield client
  ensure
    PushSender.client = original
  end

  test "sends the payload to the subscribed browser, signed with our keys" do
    with_client(FakeClient.new) do |client|
      PushSender.deliver(@subscription, { "title" => "t" })
      sent = client.sent.sole
      assert_equal [ @subscription.endpoint, "k", "a" ], sent.values_at(:endpoint, :p256dh, :auth)
      assert_equal({ "title" => "t" }, JSON.parse(sent[:message]))
      assert_equal [ "public", "private" ], sent[:vapid].values_at(:public_key, :private_key)
    end
  end

  test "a gone subscription is deleted" do
    response = Struct.new(:body).new("")
    with_client(FakeClient.new(WebPush::ExpiredSubscription.new(response, "web.push.apple.com"))) do
      PushSender.deliver(@subscription, {})
    end
    assert_not PushSubscription.exists?(@subscription.id)
  end

  test "does nothing without keys" do
    ENV["VAPID_PRIVATE_KEY"] = nil
    with_client(FakeClient.new) do |client|
      PushSender.deliver(@subscription, {})
      assert_empty client.sent
    end
  end

  test "the job delivers, and ignores a subscription that is gone" do
    with_client(FakeClient.new) do |client|
      PushNotificationJob.perform_now(@subscription.id, { "title" => "t" })
      PushNotificationJob.perform_now(0, {})
      assert_equal 1, client.sent.size
    end
  end
end
