require "test_helper"

class NotesControllerTest < ActionDispatch::IntegrationTest
  def sign_in_as(email) = post(session_url, params: { email_address: email, password: "password" })

  def save_notes(game, notes) = patch(game_notes_url(game), params: { notes: }, as: :json)

  test "a player saves their notes" do
    sign_in_as "chris@example.com"
    save_notes games(:game2player), "a\nb"

    assert_response :no_content
    assert_equal "a\nb", game_players(:chris).reload.notes
  end

  test "notes can be cleared" do
    sign_in_as "chris@example.com"
    game_players(:chris).update!(notes: "old")
    save_notes games(:game2player), ""

    assert_response :no_content
    assert_equal "", game_players(:chris).reload.notes
  end

  test "a non-player is refused" do
    sign_in_as "jules@example.com"

    assert_no_changes -> { GamePlayer.order(:id).pluck(:notes) } do
      save_notes games(:game2player), "hi"
    end
    assert_response :forbidden
  end

  test "a resigned player can still save" do
    sign_in_as "chris@example.com"
    game_players(:chris).update!(resigned_at: Time.current)
    save_notes games(:game2player), "hi"

    assert_response :no_content
  end

  test "notes stay editable after the game ends" do
    sign_in_as "chris@example.com"
    game = games(:completed_game)
    game.update!(completed_at: 11.minutes.ago)
    save_notes game, "hi"

    assert_response :no_content
  end

  test "over 2,000 characters is refused" do
    sign_in_as "chris@example.com"
    game_players(:chris).update!(notes: "old")
    save_notes games(:game2player), "x" * 2_001

    assert_response :unprocessable_entity
    assert_equal "old", game_players(:chris).reload.notes
  end
end
