require "test_helper"

class TurnEmailJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper
  include NotificationHelpers

  setup do
    opt_in users(:chris), "your_turn"
    @game = games(:game2player)
    @args = [ @game.id, users(:chris).id, @game.turn_number ]
  end

  test "sends while it is still that turn and the player is away" do
    assert_emails(1) { TurnEmailJob.perform_now(*@args) }
  end

  test "stays quiet for a passed turn, a switched-off setting, or a deleted game" do
    assert_no_emails do
      TurnEmailJob.perform_now(@game.id, users(:chris).id, @game.turn_number - 1)
      TurnEmailJob.perform_now(@game.id, users(:paula).id, @game.turn_number)
      TurnEmailJob.perform_now(0, users(:chris).id, 0)
      opt_in users(:chris)
      TurnEmailJob.perform_now(*@args)
    end
  end

  test "someone online who appears offline is still online for this" do
    Presence.create!(user: users(:chris), kind: "site", connection_id: "x", last_ping_at: Time.current)
    users(:chris).update!(preferences: users(:chris).preferences.merge("appear_offline" => true))
    assert_no_emails { TurnEmailJob.perform_now(*@args) }
  end
end
