# The unsubscribe link in notification emails. Opening it changes nothing (mail scanners open
# links); the button on the page turns off that one email.
class UnsubscribesController < ApplicationController
  allow_unauthenticated_access
  before_action :set_target

  def show
  end

  def create
    remaining = @user.preferences.fetch("email_events", []) - [ @event ]
    @user.update!(preferences: @user.preferences.merge("email_events" => remaining))
    redirect_to root_path, notice: "You won't get \"#{Notifier::EVENTS[@event]}\" emails any more."
  end

  private

  def set_target
    id, @event = Rails.application.message_verifier(:unsubscribe).verified(params[:token].to_s)
    @user = id && User.find_by(id: id)
    redirect_to root_path, alert: "That unsubscribe link isn't valid." unless @user && Notifier::EVENTS.key?(@event)
  end
end
