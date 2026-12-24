# The signed-in player's own profile. Each form saves on its own and gets a Turbo Stream back
# that fills its status line, so the page never reloads.
class ProfilesController < ApplicationController
  FLAGS = %i[allow_invites appear_offline animate_moves].freeze

  rate_limit to: 10, within: 3.minutes, only: :password,
    with: -> { save_status("password", "Too many attempts. Try again later.") }
  rate_limit to: 5, within: 10.minutes, only: :test_notification, name: "test_notification",
    with: -> { save_status("test", "Too many tests. Try again later.") }

  def show
    @user = Current.user
    @defaults = Current.user.game_defaults
    @completed_games = Current.user.completed_games.includes(game_players: :player)
  end

  def settings
    changes = params.expect(settings: [ *FLAGS, :confirm_end_turn ]).to_h
    confirm = changes.delete("confirm_end_turn")
    changes.transform_values! { |v| v == "1" }
    changes["confirm_end_turn"] = confirm if User::CONFIRM_END_TURN.key?(confirm)
    changes["email_events"] = chosen_events(params[:email_events]) if params.key?(:email_events)
    was_offline = Current.user.appear_offline?
    saved = Current.user.update(preferences: Current.user.preferences.merge(changes))
    error = saved ? save_push_choices : Current.user.errors.full_messages.to_sentence
    save_status("settings", error)
    PresenceBroadcaster.broadcast(Current.user, "site") if Current.user.appear_offline? != was_offline
  end

  def test_notification
    subscription = Current.session.push_subscription
    email = Current.user.preferences.fetch("email_events", []).any?
    return save_status("test", "Turn on a notification and save first") unless subscription || email

    if subscription
      PushNotificationJob.perform_later(subscription.id,
        { "title" => "KBC test", "body" => "Notifications are working.", "url" => profile_path, "suppress_if_visible" => false })
    end
    NotificationsMailer.with(user_id: Current.user.id).test_message.deliver_later if email
    save_status("test", success: "✓ Test sent")
  end

  def game_defaults
    save_preferences("defaults", "game_defaults" => Game.defaults_from_params(params.fetch(:game, {})))
  end

  def password
    error = change_password
    Current.user.sessions.where.not(id: Current.session.id).destroy_all unless error
    save_status("password", error)
  end

  private

  def chosen_events(raw) = Array(raw) & Notifier::EVENTS.keys

  # Push choices belong to this browser. Returns why they were refused, or nil.
  def save_push_choices
    return unless params.key?(:push)
    push = params.expect(push: [ :endpoint, :p256dh, :auth, { events: [] } ])
    events = chosen_events(push[:events])
    current = Current.session.push_subscription
    if events.empty?
      current&.destroy
      return
    end
    return "This browser hasn't allowed notifications yet" if push[:endpoint].blank?

    subscription = PushSubscription.find_or_initialize_by(endpoint: push[:endpoint])
    subscription.assign_attributes(session: Current.session, p256dh: push[:p256dh], auth: push[:auth], events: events)
    return "This browser's push service isn't supported" unless subscription.valid?
    PushSubscription.transaction do
      current.destroy if current && current.id != subscription.id
      subscription.save!
    end
    nil
  end

  # The reason the change was refused, or nil once it is done.
  def change_password
    return "Current password is wrong" unless Current.user.authenticate(params[:current_password].to_s)
    # has_secure_password silently ignores "", which would look like success.
    return "New password can't be blank" if params[:password].blank?
    changed = Current.user.update(password: params[:password].to_s, password_confirmation: params[:password_confirmation].to_s)
    Current.user.errors.full_messages.to_sentence unless changed
  end

  def save_preferences(section, changes)
    saved = Current.user.update(preferences: Current.user.preferences.merge(changes))
    save_status(section, (Current.user.errors.full_messages.to_sentence unless saved))
  end

  def save_status(section, error = nil, success: "✓ Saved")
    message = helpers.tag.span(error ? "✗ #{error}" : success, class: error ? "save-error" : "save-ok")
    render turbo_stream: turbo_stream.update("#{section}-status", message),
      status: error ? :unprocessable_content : :ok
  end
end
