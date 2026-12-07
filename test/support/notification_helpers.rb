module NotificationHelpers
  def opt_in(user, *events)
    user.update!(preferences: user.preferences.merge("email_events" => events))
  end

  def subscribe(user, *events)
    user.sessions.create!.create_push_subscription!(
      endpoint: "https://web.push.apple.com/#{SecureRandom.hex(8)}", p256dh: "k", auth: "a", events: events)
  end
end
