require "application_system_test_case"

# At phone size the log and chat move into a slide-in panel behind the 💬 toggle, and the action
# buttons float bottom-right.
class PhoneLayoutTest < ApplicationSystemTestCase
  setup do
    @game = games(:game2player)
    @chris = game_players(:chris)
  end

  test "log and chat sit behind the toggle, which badges unread chat" do
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    page.driver.browser.manage.window.resize_to(390, 844)

    visit game_path(@game)
    page.execute_script("window.localStorage.clear()") # no minimized chat left over from another test
    visit game_path(@game)

    assert_no_selector "#log-chat"
    assert_equal "fixed", page.evaluate_script("getComputedStyle(document.getElementById('end-turn-area')).position")

    ChatMessage.create!(game: @game, game_player: @chris, body: "hello there")
    assert_selector "#log-toggle-badge", text: "1"

    # Script clicks, as elsewhere in this suite: native clicks are unreliable in the headless container.
    page.execute_script("document.getElementById('log-toggle').click()")
    assert_selector "#log-chat", text: "hello there"
    assert_selector "#log-toggle-badge", visible: :hidden

    page.execute_script("document.getElementById('turn-state').click()") # a tap outside closes it
    assert_no_selector "#log-chat"
  end

  test "a touch tap on the score shows its breakdown in the popup" do
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    visit game_path(@game)

    # A real touch tap through CDP. Don't rely on (hover: none): some Android browsers report hover.
    x, y = page.evaluate_script("(() => { const b = document.querySelector('.score-container').getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; })()")
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x:, y: } ])
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])

    assert_selector ".tile-popup.show", text: "Total"
  end
end
