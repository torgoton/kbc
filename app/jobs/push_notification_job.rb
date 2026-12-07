class PushNotificationJob < ApplicationJob
  queue_as :default

  def perform(subscription_id, payload)
    # Delivery arrives with PushSender.
  end
end
