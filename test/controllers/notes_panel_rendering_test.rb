require "test_helper"

class NotesPanelRenderingTest < ActionDispatch::IntegrationTest
  def show_as(email)
    post session_url, params: { email_address: email, password: "password" }
    get game_url(games(:game2player))
  end

  test "a player sees their saved notes, minimized" do
    game_players(:chris).update!(notes: "take the harbor")
    show_as "chris@example.com"

    assert_select "#log-chat #notes.minimized textarea[maxlength='2000']", text: /take the harbor/
  end

  test "an observer gets no notes pane" do
    show_as "jules@example.com"

    assert_response :success
    assert_select "#notes", count: 0
    assert_select ".notes-divider", count: 0
  end

  test "another player's notes never reach the page" do
    games(:game2player).game_players.where.not(id: game_players(:chris).id).first.update!(notes: "secret-plan")
    show_as "chris@example.com"

    assert_not_includes response.body, "secret-plan"
  end
end
