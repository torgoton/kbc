require "test_helper"

class NotificationsMailerTest < ActionMailer::TestCase
  def mail_for(action, **params)
    NotificationsMailer.with(user_id: users(:chris).id, **params).public_send(action)
  end

  def parts(mail) = [ mail.html_part, mail.text_part ].map { |part| part.body.decoded }

  test "your turn has both parts, the game link, header image and unsubscribe" do
    game = games(:game2player)
    mail = mail_for(:your_turn, game_id: game.id)
    assert_equal [ "chris@example.com" ], mail.to
    assert_equal "Paula moved. Your turn in game #{game.id}", mail.subject
    parts(mail).each do |body|
      assert_match "/games/#{game.id}", body
      assert_match "/unsubscribe?token=", body
      assert_match "/profile", body
      assert_match "Take your turn", body
    end
    assert_equal "email_header.png", mail.attachments.inline.first.filename
  end

  test "invited links to the invitation" do
    game = Game.create!(state: "waiting", invited_user: users(:chris))
    game.players << users(:paula)
    mail = mail_for(:invited, game_id: game.id)
    assert_equal "Paula invited you to a game", mail.subject
    parts(mail).each do |body|
      assert_match "See invitation", body
      assert_match "/games/#{game.id}", body
      assert_match "Expansions:", body
    end
  end

  test "declined offers a new table" do
    mail = mail_for(:declined, decliner: "Paula")
    assert_equal "Paula declined your invitation", mail.subject
    parts(mail).each do |body|
      assert_match "Open a new table", body
      assert_match "/games/new", body
    end
  end

  test "game ended has the result, scores, rating change, Rematch and final position" do
    game = games(:completed_game)
    game_players(:chris_in_completed_game).update!(rating_before: 1500, rating_after: 1520)
    mail = mail_for(:game_ended, game_id: game.id)
    assert_equal "You won game #{game.id}", mail.subject
    parts(mail).each do |body|
      assert_match "/games/new?rematch=#{game.id}", body
      assert_match "See final position", body
      assert_match "1520", body
      assert_match "+20", body
      assert_match "10", body
    end
  end

  test "chat quotes the message, escaped, with a Reply button" do
    message = games(:game2player).chat_messages.create!(game_player: game_players(:paula), body: "<b>hi</b>")
    mail = mail_for(:chat, message_id: message.id)
    assert_equal "Paula sent a message in game #{message.game_id}", mail.subject
    assert_includes mail.html_part.body.decoded, "&lt;b&gt;hi&lt;/b&gt;"
    assert_includes mail.text_part.body.decoded, "<b>hi</b>"
    parts(mail).each { |body| assert_match "Reply", body }
  end

  test "test message has no unsubscribe link" do
    mail = mail_for(:test_message)
    parts(mail).each do |body|
      assert_match "Notifications are working", body
      assert_no_match "/unsubscribe", body
    end
  end

  test "missing records send nothing" do
    assert_no_emails do
      %i[your_turn invited game_ended].each { |action| mail_for(action, game_id: 0).deliver_now }
      mail_for(:chat, message_id: 0).deliver_now
      NotificationsMailer.with(user_id: 0).test_message.deliver_now
    end
  end
end
