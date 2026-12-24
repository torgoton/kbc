require "application_system_test_case"

class TurnReplaySystemTest < ApplicationSystemTestCase
  setup do
    @scenario = GameScenario.new
    @game = @scenario.game
    @game.game_players.find { |gp| gp.order == 0 }.update!(player: users(:chris))
    play_turn
    @hexes = play_turn
  end

  test "replays their turn on the board, then puts the live board back" do
    open_game
    before = page_state
    now = supply
    click_replay
    assert_button "Stop replay"
    assert_no_selector "#{hex(0)} .hex-settlement"
    assert_equal now + 3, supply
    assert_selector ".player-tiles[inert]", visible: :all, count: 2
    assert_selector "#{hex(0)}.replay-hex .hex-settlement"
    assert_selector "#replay-caption", text: "built a settlement"
    assert page.evaluate_script(<<~JS), "the caption covers the map"
      document.getElementById("replay-caption").getBoundingClientRect().bottom <= document.getElementById("board-viewport").getBoundingClientRect().top
    JS
    page.save_screenshot(ENV["REPLAY_SHOTS"] + "/desk.png") if ENV["REPLAY_SHOTS"]
    assert_selector "#{hex(2)}.replay-hex .hex-settlement", wait: 10
    assert_button "Replay last turn", wait: 10
    assert_live before
    assert_equal now, supply
    assert_no_selector ".player-area [inert]", visible: :all
  end

  test "stopping, or a move arriving, puts the live board back at once" do
    open_game
    before = page_state
    click_replay
    assert_no_selector "#{hex(0)} .hex-settlement"
    click_replay
    assert_button "Replay last turn"
    assert_live before

    click_replay
    assert_no_selector "#{hex(0)} .hex-settlement"
    mine = @scenario.buildable_cells.first
    @scenario.build_settlement(at: mine)
    GameBroadcaster.new(@game).game_update
    assert_selector "#map-cell-#{mine.join('-')} .hex-settlement"
    3.times { |n| assert_selector "#{hex(n)} .hex-settlement" }
    assert_no_selector ".replay-hex"
  end

  test "clicking a hex during a replay stops it and plays the move" do
    open_game
    click_replay
    assert_no_selector "#{hex(0)} .hex-settlement"
    target = (@scenario.buildable_cells - @hexes).last
    page.execute_script("document.getElementById('map-cell-#{target.join('-')}').dispatchEvent(new MouseEvent('click', { bubbles: true }))")
    assert_selector "#map-cell-#{target.join('-')} .hex-settlement"
    assert_selector "#{hex(0)} .hex-settlement"
  end

  test "with Animate moves off it steps through without motion" do
    users(:chris).update!(preferences: { "animate_moves" => false })
    open_game
    count_animations
    click_replay
    assert_selector "#{hex(1)}.replay-hex .hex-settlement", wait: 10
    assert_equal 0, page.evaluate_script("window.animated")
  end

  test "on a phone pieces drop in, and nothing crosses the page" do
    page.driver.browser.manage.window.resize_to(390, 844)
    open_game
    count_animations
    page.execute_script("window.flew = 0; new MutationObserver(l => l.forEach(m => window.flew += m.addedNodes.length)).observe(document.body, { childList: true })")
    click_replay
    assert_selector "#{hex(1)}.replay-hex .hex-settlement", wait: 10
    assert_operator page.evaluate_script("window.animated"), :>, 0
    assert_equal 0, page.evaluate_script("window.flew")
    page.save_screenshot(ENV["REPLAY_SHOTS"] + "/phone.png") if ENV["REPLAY_SHOTS"]
  end

  private

  def play_turn
    hexes = Array.new(3) { @scenario.buildable_cells.first.tap { |hex| @scenario.build_settlement(at: hex) } }
    @scenario.set_mandatory(0)
    @scenario.end_turn
    hexes
  end

  def open_game
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    visit game_path(@game)
    assert_button "Replay last turn"
    assert_selector ".hex.selectable"
  end

  def hex(n) = "#map-cell-#{@hexes[n].join('-')}"

  def click_replay = page.execute_script("document.querySelector('.replay-btn').click()")

  # The board, and the panel parts a replay stands in for (the header's clock and presence move on their own).
  def page_state = page.evaluate_script(<<~JS)
    [document.getElementById("board").innerHTML, ...[...document.querySelectorAll(".score-container, .player-stats, .player-tiles")].map(el => el.outerHTML)].join()
  JS

  def supply = find("#game_player_#{@game.game_players.find { |gp| gp.order == 1 }.id} .settlement-count").text.to_i

  # Compared in the page's own terms, not as a wall of HTML in the failure.
  def assert_live(before) = assert(page_state == before, "the live game was not put back as it was")

  def count_animations
    page.execute_script("window.animated = 0; const real = Element.prototype.animate; Element.prototype.animate = function (...a) { window.animated++; return real.apply(this, a) }")
  end
end
