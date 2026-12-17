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

  test "a touch tap on the score shows its breakdown in the popup, also after a Turbo visit" do
    open_game
    touch ".score-container"
    assert_selector ".tile-popup.show", text: "Total"

    page.execute_script("window.sameWindow = true; Turbo.visit(location.href, { action: 'replace' })")
    assert_no_selector ".tile-popup.show" # the visit replaced the body
    assert_selector ".score-container"
    touch ".score-container"
    assert_selector ".tile-popup.show", text: "Total"
    assert page.evaluate_script("window.sameWindow"), "expected a Turbo visit, not a full load"
  end

  test "a long press on a tile reads it and a tap selects it" do
    give_chris_a_paddock
    open_game
    assert_selector ".player-tile.tile-activatable"

    touch ".player-tile", hold: 0.7
    assert_selector ".tile-popup.show", text: /\S/
    sleep 0.5 # Chrome sends a click when the finger lifts: it must not select the tile
    assert_equal "mandatory", @game.reload.current_action["type"]
    assert_selector ".tile-popup.show"

    touch ".player-tile"
    assert_selector "#current-action[data-type='paddock']", visible: false
    assert_no_selector ".tile-popup.show"
  end

  test "a hovering pen shows the popup like a mouse, and its tap selects" do
    give_chris_a_paddock
    open_game

    x, y = center(".player-tile")
    pen "mouseMoved", x - 1, y
    pen "mouseMoved", x, y
    assert_selector ".tile-popup.show", text: /\S/
    box = page.evaluate_script("(() => { const b = document.querySelector('.tile-popup').getBoundingClientRect(); return [b.left, b.right, innerWidth]; })()")
    assert_operator box[0], :>=, 0
    assert_operator box[1], :<=, box[2]

    pen "mouseMoved", 5, 5
    assert_no_selector ".tile-popup.show"

    pen "mouseMoved", x, y
    pen "mousePressed", x, y, button: "left", buttons: 1, clickCount: 1
    pen "mouseReleased", x, y, button: "left", clickCount: 1
    assert_selector "#current-action[data-type='paddock']", visible: false
  end

  test "the menu's Reload does a full page load" do
    open_game
    page.execute_script("window.sameWindow = true")
    find(".hamburger-btn").click
    click_on "Reload"
    assert_selector ".hamburger-menu", visible: :hidden
    assert_selector ".score-container"
    assert_not page.evaluate_script("!!window.sameWindow")
  end

  private

  def open_game
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    visit game_path(@game)
    assert_selector ".score-container"
  end

  def give_chris_a_paddock
    @game.boards = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ]
    @game.board_contents = BoardState.new.tap { |b| b.place_settlement(1, 6, @chris.order) }
    @game.update!(current_action: { "type" => "mandatory" }, mandatory_count: Game::MANDATORY_COUNT)
    @chris.update!(tiles: [ { "klass" => "PaddockTile", "from" => "[3, 3]", "used" => false } ])
  end

  def center(selector)
    page.evaluate_script("(() => { const b = document.querySelector(#{selector.to_json}).getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; })()")
  end

  # Real input through CDP, so the browser makes the pointer events itself.
  def touch(selector, hold: 0)
    x, y = center(selector)
    cdp "Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x:, y: } ]
    sleep hold
    cdp "Input.dispatchTouchEvent", type: "touchEnd", touchPoints: []
  end

  def pen(type, x, y, **opts)
    cdp "Input.dispatchMouseEvent", type:, x:, y:, pointerType: "pen", **opts
  end

  def cdp(cmd, **params) = page.driver.browser.execute_cdp(cmd, **params)
end
