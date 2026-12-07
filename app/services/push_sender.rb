# Web Push delivery. The VAPID key pair in ENV is what proves to the browser's push service that
# a notification comes from this server.
class PushSender
  class_attribute :client, default: WebPush

  TTL = 1.day.to_i

  def self.configured? = ENV["VAPID_PUBLIC_KEY"].present? && ENV["VAPID_PRIVATE_KEY"].present?

  def self.deliver(subscription, payload)
    return unless configured?
    client.payload_send(
      message: payload.to_json,
      endpoint: subscription.endpoint, p256dh: subscription.p256dh, auth: subscription.auth,
      vapid: {
        subject: ENV.fetch("VAPID_SUBJECT", "https://kbc.chrisschumann.dev"),
        public_key: ENV["VAPID_PUBLIC_KEY"], private_key: ENV["VAPID_PRIVATE_KEY"]
      },
      ttl: TTL, open_timeout: 10, read_timeout: 10
    )
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription
    subscription.destroy
  end
end
