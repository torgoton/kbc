require "test_helper"

class ChatEmailJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper
  include NotificationHelpers

  setup do
    opt_in users(:paula), "chat"
    @game = games(:game2player)
  end

  def say(body) = @game.chat_messages.create!(game_player: game_players(:chris), body: body)

  test "one email per 30 minutes of chatter" do
    first = say("hi")
    second = say("again")
    assert_emails(1) { [ first, second ].each { |m| ChatEmailJob.perform_now(m.id) } }
    travel 31.minutes
    assert_emails(1) { ChatEmailJob.perform_now(say("later").id) }
  end

  test "stays quiet when the reader is online or the message is gone" do
    message = say("hi")
    Presence.create!(user: users(:paula), kind: "site", connection_id: "x", last_ping_at: Time.current)
    assert_no_emails do
      ChatEmailJob.perform_now(message.id)
      ChatEmailJob.perform_now(0)
    end
  end
end
