require "test_helper"

class NotifierTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ActionMailer::TestHelper
  include NotificationHelpers

  def mail_to(user, action)
    ->(job) { job["arguments"][1] == action.to_s && job["arguments"][3]["params"]["user_id"] == user.id }
  end

  def mail_actions
    enqueued_jobs.select { |j| j["job_class"] == "ActionMailer::MailDeliveryJob" }
      .map { |j| [ j["arguments"][1], j["arguments"][3]["params"]["user_id"] ] }
  end

  test "nothing is enqueued when everything is off" do
    assert_no_enqueued_jobs { Notifier.game_ended(games(:completed_game)) }
  end

  test "passing the turn pushes at once and emails five minutes later, untimed only" do
    opt_in users(:paula), "your_turn"
    subscribe users(:paula), "your_turn"
    game = games(:game2player)
    freeze_time do
      assert_enqueued_with(job: TurnEmailJob, at: 5.minutes.from_now) { game.update!(current_player: game_players(:paula)) }
    end
    assert_enqueued_jobs 1, only: PushNotificationJob
    push = enqueued_jobs.find { |j| j["job_class"] == "PushNotificationJob" }["arguments"].last
    assert_equal "/games/#{game.id}", push["url"]
    assert push["suppress_if_visible"]

    clear_enqueued_jobs
    game.update!(speed: "blitz", current_player: game_players(:chris))
    game.update!(current_player: game_players(:paula))
    assert_no_enqueued_jobs only: TurnEmailJob
    assert_enqueued_jobs 1, only: PushNotificationJob
  end

  test "a turn change followed by another save in the same transaction still notifies" do
    opt_in users(:paula), "your_turn"
    game = games(:game2player)
    assert_enqueued_jobs 1, only: TurnEmailJob do
      Game.transaction do
        game.update!(current_player: game_players(:paula))
        game.update!(move_count: 5)
      end
    end
    assert_no_enqueued_jobs(only: TurnEmailJob) { game.update!(move_count: 6) }
  end

  test "ending a turn through the engine notifies the next player" do
    scenario = GameScenario.new
    next_player = scenario.game.game_players.find { |gp| gp.order == 1 }.player
    opt_in next_player, "your_turn"
    3.times { |i| scenario.build_settlement(at: scenario.game.tap(&:instantiate).board_contents.buildable_cells_for(0, "G").min) }
    assert_enqueued_jobs(1, only: TurnEmailJob) { scenario.end_turn }
  end

  test "real-time invites push but do not email" do
    opt_in users(:chris), "invited"
    subscribe users(:chris), "invited"
    game = Game.create!(state: "waiting", realtime: true, invited_user: users(:chris))
    game.players << users(:paula)
    Notifier.invited(game)
    assert_enqueued_jobs 1, only: PushNotificationJob
    assert_empty mail_actions
  end

  test "resigning ends the game and tells both players" do
    opt_in users(:chris), "game_ended"
    opt_in users(:paula), "game_ended"
    game_players(:paula).resign!(message: "Paula resigned", deliberate: true)
    assert_equal [ [ "game_ended", users(:chris).id ], [ "game_ended", users(:paula).id ] ].sort_by(&:last), mail_actions.sort_by(&:last)
  end

  test "chat reaches the opponent in untimed games only, and system lines notify nobody" do
    opt_in users(:paula), "chat"
    subscribe users(:paula), "chat"
    game = games(:game2player)
    assert_enqueued_jobs(1, only: ChatEmailJob) do
      assert_enqueued_jobs(1, only: PushNotificationJob) { game.chat_messages.create!(game_player: game_players(:chris), body: "hi") }
    end
    assert_no_enqueued_jobs(only: [ ChatEmailJob, PushNotificationJob ]) do
      game.chat_messages.create!(body: "Game ended.")
      game.update!(speed: "blitz")
      game.chat_messages.create!(game_player: game_players(:chris), body: "fast")
      game.update!(speed: nil, realtime: true)
      game.chat_messages.create!(game_player: game_players(:chris), body: "live")
    end
  end

  def pushes
    enqueued_jobs.select { |j| j["job_class"] == "PushNotificationJob" }.map { |j| j["arguments"].last["title"] }
  end

  test "the turn that ends the game does not tell anyone it is their turn" do
    game = Game.create!(state: "waiting")
    [ users(:chris), users(:paula) ].each { |u| game.add_player(u) }
    game.start
    game.reload
    last = game.game_players.max_by(&:order)
    game.update!(end_trigger_count: 1, mandatory_count: 0, current_player: last)
    game.game_players.each { |gp| subscribe gp.player, "your_turn", "game_ended" }
    clear_enqueued_jobs
    TurnEngine.new(game).end_turn
    assert game.reload.completed?
    assert_equal [ "Game ended", "Game ended" ], pushes
  end

  test "a round wrap that hands the turn around tells only whoever ends up with it, once" do
    subscribe users(:chris), "your_turn"
    subscribe users(:paula), "your_turn"
    game = games(:game2player)
    game.announce_turn_afterwards do
      game.update!(current_player: game_players(:paula))
      game.update!(current_player: game_players(:chris))
    end
    assert_equal [ "Your turn" ], pushes
    job = enqueued_jobs.find { |j| j["job_class"] == "PushNotificationJob" }
    assert_equal users(:chris), PushSubscription.find(job["arguments"].first).session.user
  end
end
