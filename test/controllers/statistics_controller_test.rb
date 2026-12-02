require "test_helper"

class StatisticsControllerTest < ActionDispatch::IntegrationTest
  def sign_in(user = users(:chris))
    post session_url, params: { email_address: user.email_address, password: "password" }
  end

  test "unauthenticated user is redirected" do
    get statistics_url
    assert_response :redirect
  end

  test "menu links to Statistics" do
    sign_in
    get statistics_url
    assert_select "ul.hamburger-menu a[href=?]", statistics_path, text: "Statistics"
  end

  # Gives each user enough rated games (on a throwaway table) to not be provisional.
  def establish(*users)
    filler = Game.create!(state: "waiting")
    users.each do |user|
      Rating::CONFIG[:provisional_games].times { GamePlayer.create!(game: filler, user_id: user.id, rating_after: user.rating) }
    end
  end

  test "top players table lists the top 5 by rating with win stats" do
    games(:completed_game).update!(state: "playing") # isolate from fixture history
    users(:chris).update!(rating: 1700)
    users(:paula).update!(rating: 1650)
    users(:jules).update!(rating: 1600)
    extras = %w[Dee Eve Fay].each_with_index.map do |h, i|
      User.create!(handle: h, email_address: "#{h.downcase}@example.com", password: "password",
        approved: true, rating: 1500 - i * 10)
    end
    establish(users(:chris), users(:paula), users(:jules), *extras)
    User.create!(handle: "Zed", email_address: "zed@example.com", password: "password",
      approved: true, rating: 1900) # provisional: no rated games, so omitted

    # Chris beats Paula in one completed game, then loses to her in another.
    [ [ 10, 6 ], [ 5, 9 ] ].each do |chris_score, paula_score|
      game = Game.create!(state: "waiting")
      game.add_player(users(:chris))
      game.add_player(users(:paula))
      game.game_players.find_by!(user_id: users(:chris).id).update!(order: 0, rating_after: (1750 if chris_score == 10))
      game.game_players.find_by!(user_id: users(:paula).id).update!(order: 1)
      game.update!(state: "completed", scores: {
        "0" => { "total" => chris_score }, "1" => { "total" => paula_score }
      })
    end

    sign_in
    get statistics_url
    assert_response :success

    rows = css_select("#top-players tbody tr").map { |tr| tr.css("td").map { |td| td.text.strip } }
    assert_equal [
      [ "Chris", "1700", "1750", "2", "50%", "1", "7.5", "LW" ],
      [ "Paula", "1650", "1650", "2", "50%", "1", "7.5", "WL" ],
      [ "Jules", "1600", "1600", "0", "0%", "0", "—", "" ],
      [ "Dee", "1500", "1500", "0", "0%", "0", "—", "" ],
      [ "Eve", "1490", "1490", "0", "0%", "0", "—", "" ]
    ], rows
    assert_select "body.default"
  end

  test "notable games section lists records with links to their games" do
    games(:completed_game).update!(state: "playing")
    game = Game.create!(state: "waiting")
    game.add_player(users(:chris))
    game.add_player(users(:paula))
    game.game_players.find_by!(user_id: users(:chris).id).update!(order: 0)
    game.game_players.find_by!(user_id: users(:paula).id).update!(order: 1)
    game.update!(state: "completed", scores: { "0" => { "total" => 20 }, "1" => { "total" => 12 } })
    t = Time.zone.parse("2026-01-01 12:00")
    [ t, t + 2.hours ].each { |at| Move.create!(game: game, action: "build", deliberate: true, created_at: at) }

    sign_in
    get statistics_url

    assert_select "#notable-games tr", text: /Highest winning score\s+20\s+Game #{game.id}/
    assert_select "#notable-games tr", text: /Shortest game\s+about 2 hours/
    assert_select "#notable-games a[href=?]", game_path(game), minimum: 1
  end
end
