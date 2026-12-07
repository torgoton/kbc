# One email per Notifier event. Everything is looked up by id when the mail is built, so a
# table or game deleted in the meantime simply sends nothing.
class NotificationsMailer < ApplicationMailer
  layout "notifications_mailer"
  helper :notifications_mailer, :rating

  HEADER = "email_header.png".freeze

  before_action { @user = User.find_by(id: params[:user_id]) }

  def your_turn
    return unless load_game
    deliver_event "your_turn", "#{@opponent.handle} moved. Your turn in game #{@game.id}"
  end

  def invited
    return unless @user && (@game = Game.find_by(id: params[:game_id])) && (@opener = @game.opener)
    deliver_event "invited", "#{@opener.handle} invited you to a game"
  end

  def declined
    return unless @user
    @decliner = params[:decliner]
    deliver_event "declined", "#{@decliner} declined your invitation"
  end

  def game_ended
    return unless load_game && (@me = @game.game_players.find { |gp| gp.user_id == @user.id })
    winners = @game.winners
    @result = if winners.size > 1 then "draw"
    elsif winners.include?(@me) then "won"
    else "lost"
    end
    deliver_event "game_ended", @result == "draw" ? "Game #{@game.id} ended in a draw" : "You #{@result} game #{@game.id}"
  end

  def chat
    return unless @user && (@message = ChatMessage.find_by(id: params[:message_id])) && @message.game_player
    deliver_event "chat", "#{@message.game_player.player.handle} sent a message in game #{@message.game_id}"
  end

  def test_message
    return unless @user
    deliver_event nil, "KBC test notification"
  end

  private

  def load_game
    @user && (@game = Game.find_by(id: params[:game_id])) &&
      (@opponent = @game.game_players.find { |gp| gp.user_id != @user.id }&.player)
  end

  def deliver_event(event, subject)
    @unsubscribe_token = event && Rails.application.message_verifier(:unsubscribe).generate([ @user.id, event ])
    attachments.inline[HEADER] = File.binread(Rails.root.join("app/assets/images", HEADER))
    mail to: @user.email_address, subject: subject
  end
end
