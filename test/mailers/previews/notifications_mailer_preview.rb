# Preview at http://localhost:3000/rails/mailers/notifications_mailer (uses your dev data)
class NotificationsMailerPreview < ActionMailer::Preview
  def your_turn = mail(:your_turn, Game.playing.last)
  def invited = mail(:invited, Game.where.not(invited_user_id: nil).last || Game.waiting.last)
  def game_ended = mail(:game_ended, Game.completed.last)
  def declined = NotificationsMailer.with(user_id: User.first.id, decliner: User.last.handle).declined
  def test_message = NotificationsMailer.with(user_id: User.first.id).test_message

  def chat
    message = ChatMessage.where.not(game_player_id: nil).last
    NotificationsMailer.with(user_id: User.first.id, message_id: message&.id).chat
  end

  private

  def mail(action, game)
    NotificationsMailer.with(user_id: game&.game_players&.first&.user_id, game_id: game&.id).public_send(action)
  end
end
