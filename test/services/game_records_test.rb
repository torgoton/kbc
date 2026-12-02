require "test_helper"

class GameRecordsTest < ActiveSupport::TestCase
  setup { games(:completed_game).update!(state: "playing") } # isolate from fixture history

  # players: { user => score }, in seat order; options: ratings: [..], resigned: user
  def completed_game(players, ratings: [], resigned: nil, started_at: nil, ended_at: nil)
    game = Game.create!(state: "waiting")
    players.each_key { |user| game.add_player(user) }
    players.each_key.with_index do |user, i|
      gp = game.game_players.find_by!(user_id: user.id)
      gp.update!(order: i, rating_before: ratings[i], resigned_at: (Time.current if user == resigned))
    end
    game.update!(state: "completed", scores: players.values.each_with_index.to_h { |s, i| [ i.to_s, { "total" => s } ] })
    gp = game.game_players.first
    { started_at => 1, ended_at => 2 }.each do |time, _|
      Move.create!(game: game, game_player: gp, action: "build", deliberate: true, created_at: time) if time
    end
    game
  end

  test "score records use completed games without resignations" do
    chris, paula, jules = users(:chris), users(:paula), users(:jules)
    blowout = completed_game({ chris => 20, paula => 12 })
    close = completed_game({ chris => 9, jules => 8 })
    completed_game({ chris => 99, paula => 0 }, resigned: paula)

    records = GameRecords.new.records

    assert_equal [ blowout, 20 ], records[:highest_winning_score].values_at(:game, :value)
    assert_equal [ close, 9 ], records[:lowest_winning_score].values_at(:game, :value)
    assert_equal [ blowout, 12 ], records[:highest_losing_score].values_at(:game, :value)
    assert_equal [ blowout, 8 ], records[:biggest_blowout].values_at(:game, :value)
    assert_equal [ close, 1 ], records[:closest_finish].values_at(:game, :value)
  end

  test "biggest upset is the win over the highest-rated gap" do
    chris, paula, jules = users(:chris), users(:paula), users(:jules)
    completed_game({ chris => 10, paula => 5 }, ratings: [ 1500, 1600 ])
    upset = completed_game({ jules => 12, paula => 5 }, ratings: [ 1400, 1700 ])
    completed_game({ chris => 3, paula => 9 }, ratings: [ 1600, 1500 ])

    record = GameRecords.new.records[:biggest_upset]

    assert_equal [ upset, 300 ], record.values_at(:game, :value)
  end

  test "shortest and longest game span first to last deliberate move" do
    chris, paula = users(:chris), users(:paula)
    t = Time.zone.parse("2026-01-01 12:00")
    quick = completed_game({ chris => 10, paula => 5 }, started_at: t, ended_at: t + 1.hour)
    slow = completed_game({ chris => 10, paula => 5 }, started_at: t, ended_at: t + 3.days)
    completed_game({ chris => 10, paula => 5 }, started_at: t) # one move: no duration

    records = GameRecords.new.records

    assert_equal [ quick, 3600 ], records[:shortest_game].values_at(:game, :value)
    assert_equal [ slow, 3.days.to_i ], records[:longest_game].values_at(:game, :value)
  end
end
