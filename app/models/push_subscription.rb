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
class PushSubscription < ApplicationRecord
  # Our server POSTs to whatever endpoint a browser hands us, so only real push services.
  SERVICES = %w[fcm.googleapis.com push.services.mozilla.com push.apple.com notify.windows.com].freeze

  belongs_to :session

  validates :p256dh, :auth, presence: true
  validate :endpoint_is_a_push_service

  private

  def endpoint_is_a_push_service
    uri = URI.parse(endpoint.to_s)
    return if uri.scheme == "https" && SERVICES.any? { |s| uri.host == s || uri.host&.end_with?(".#{s}") }
    errors.add(:endpoint, "is not a known push service")
  rescue URI::InvalidURIError
    errors.add(:endpoint, "is not a known push service")
  end
end
