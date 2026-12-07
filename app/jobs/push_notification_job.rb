class PushNotificationJob < ApplicationJob
  queue_as :default

  def perform(subscription_id, payload)
    subscription = PushSubscription.find_by(id: subscription_id)
    PushSender.deliver(subscription, payload) if subscription
  end
end
