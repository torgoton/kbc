# The one place game code goes to tell a player something happened.
module Notifier
  EVENTS = {
    "your_turn" => "Your turn",
    "invited" => "Invited to a game",
    "declined" => "Invitation declined",
    "game_ended" => "Game ended",
    "chat" => "Chat message"
  }.freeze

  # Wait before emailing about something the player may well see for themselves.
  EMAIL_DELAY = 5.minutes

  class << self
    def your_turn(game)
      user = game.current_player.player
      push(user, "your_turn", title: "Your turn", body: "Game #{game.id}", path: paths.game_path(game), suppress_if_visible: true)
      return unless game.untimed? && user.email?("your_turn")
      TurnEmailJob.set(wait: EMAIL_DELAY).perform_later(game.id, user.id, game.turn_number)
    end

    def invited(game)
      user = game.invited_user
      return unless user
      push(user, "invited", title: "You're invited", body: "#{game.opener.handle} invited you to #{game.name ? "“#{game.name}”" : "a game"}", path: paths.game_path(game))
      # A Real Time table is only joinable while its owner waits, so an email would arrive too late.
      email(user, "invited", game_id: game.id) unless game.realtime?
    end

    def declined(owner, decliner_handle)
      push(owner, "declined", title: "Invitation declined", body: "#{decliner_handle} declined your invitation", path: paths.new_game_path)
      email(owner, "declined", decliner: decliner_handle)
    end

    def game_ended(game)
      game.game_players.each do |gp|
        push(gp.player, "game_ended", title: "Game ended", body: "Game #{game.id} is over", path: paths.game_path(game))
        email(gp.player, "game_ended", game_id: game.id)
      end
    end

    def chat(message)
      return unless message.game_player && message.game.untimed?
      reader = message.game.game_players.where.not(id: message.game_player_id).first&.player
      return unless reader
      push(reader, "chat", title: "#{message.game_player.player.handle} in game #{message.game_id}",
        body: message.body, path: paths.game_path(message.game_id), suppress_if_visible: true)
      ChatEmailJob.set(wait: EMAIL_DELAY).perform_later(message.id) if reader.email?("chat")
    end

    private

    def paths = Rails.application.routes.url_helpers

    def push(user, event, title:, body:, path:, suppress_if_visible: false)
      payload = { "title" => title, "body" => body, "url" => path, "suppress_if_visible" => suppress_if_visible }
      user.push_subscriptions.each do |subscription|
        PushNotificationJob.perform_later(subscription.id, payload) if subscription.events.include?(event)
      end
    end

    def email(user, event, **params)
      return unless user.email?(event)
      NotificationsMailer.with(user_id: user.id, **params).public_send(event).deliver_later
    end
  end
end
