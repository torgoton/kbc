class ChatEmailJob < ApplicationJob
  queue_as :default

  QUIET_PERIOD = 30.minutes

  def perform(message_id)
    message = ChatMessage.find_by(id: message_id)
    return unless message&.game_player
    reader = message.game.game_players.where.not(id: message.game_player_id).first&.player
    return unless reader&.email?("chat") && !Presence.online?(reader.id, "site")
    # One email per burst of chatter: only the first message after a quiet period.
    earlier = message.game.chat_messages.where(game_player_id: message.game_player_id,
      created_at: (message.created_at - QUIET_PERIOD)...message.created_at)
    return if earlier.exists?
    NotificationsMailer.with(user_id: reader.id, message_id: message.id).chat.deliver_now
  end
end
