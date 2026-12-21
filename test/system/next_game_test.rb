require "application_system_test_case"

class NextGameTest < ApplicationSystemTestCase
  test "Next Game takes me from a game I am waiting in to the one where it is my turn" do
    sign_in(email_address: "chris@example.com")
    assert_current_path dashboard_path

    visit game_path(games(:paula_turn_game))
    click_button "Next Game"

    assert_current_path game_path(games(:game2player))
    assert_button "End turn"
  end
end
