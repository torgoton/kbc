# Runs a few minutes after the turn passed: only worth an email if it is still that turn and the
# player hasn't come to look.
class TurnEmailJob < ApplicationJob
  queue_as :default

  def perform(game_id, user_id, turn_number)
    game = Game.find_by(id: game_id)
    return unless game&.playing? && game.turn_number == turn_number && game.current_player&.user_id == user_id
    user = game.current_player.player
    return unless user.email?("your_turn") && !Presence.online?(user.id, "site")
    NotificationsMailer.with(user_id: user.id, game_id: game.id).your_turn.deliver_now
  end
end
