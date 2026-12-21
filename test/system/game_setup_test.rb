require "application_system_test_case"

class GameSetupSystemTest < ApplicationSystemTestCase
  # The terrain and special hexes of the board on the page, hex by hex.
  def drawn_board
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".quadrant .hex")].map(h => h.id + h.className.match(/terrain-[a-z]/)?.[0])
    JS
  end

  test "a custom table is previewed, then played as previewed" do
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    visit new_game_path
    assert_no_selector "fieldset.setup-custom"

    select "Custom", from: "Setup"
    assert_selector ".random-quadrant", count: 4
    [ 2, 5, 16, 12 ].each_with_index { |id, i| select Boards::BoardSection.label(id), from: "game_setup_board_#{i}" }
    assert_no_selector ".random-quadrant"
    assert find("#game_setup_board_1 option[value='2']").disabled?
    assert_not find("#game_setup_board_0 option[value='2']").disabled?

    upright = drawn_board
    check "game_setup_rotated_0"
    assert_selector ".board-preview[aria-label*='(rotated)']"
    previewed = drawn_board
    assert_not_equal upright, previewed

    select "Miners", from: "Goal 1"
    select "Choose", from: "Tasks"
    select "Road", from: "Task 1"
    assert_selector "turbo-frame li", text: "Road"
    fill_in "Name (optional)", with: "Friday duel"
    click_on "Create Game"
    assert_text "Friday duel"

    game = Game.last
    game.add_player(users(:paula))
    game.start
    visit game_path(game)
    assert_selector "#game-area"
    assert_equal previewed, drawn_board
    assert_includes game.goals, "miners"
    assert_equal %w[road], game.tasks
  end
end
