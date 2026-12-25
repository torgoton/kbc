require "application_system_test_case"

# Moves animate as they arrive on an open page.
class LiveMovesSystemTest < ApplicationSystemTestCase
  setup do
    @scenario = GameScenario.new
    @game = @scenario.game
    @game.game_players.find { |gp| gp.order == 0 }.update!(player: users(:chris))
  end

  test "a build flies from the supply, a move slides from its old hex, an undo lifts the piece off" do
    @scenario.place_settlement(0, at: [ 0, 5 ])
    open_game
    hex = build
    assert_piece hex
    page.save_screenshot(ENV["REPLAY_SHOTS"] + "/live.png") if ENV["REPLAY_SHOTS"]
    flight = flights.sole
    assert_near box(".settlement-icon"), flight["from"]
    assert_near box("#{cell(hex)} .hex-settlement"), flight["to"]

    record
    @scenario.undo
    broadcast
    assert_no_selector "#{cell(hex)} .hex-settlement"
    assert_operator wait_for_flight["to"]["y"], :<, flight["to"]["y"]

    from = box("#{cell([ 0, 5 ])} .hex-settlement")
    record
    @game.reload.instantiate
    @game.board_contents.move_settlement(0, 5, 3, 5)
    @game.save!
    broadcast
    assert_piece [ 3, 5 ]
    assert_near from, flights.sole["from"]
    assert_settled
  end

  test "a tile picked up flies to the player whose turn it is" do
    spot = [ 5, 5 ]
    @scenario.place_tile("PaddockTile", at: spot, qty: 2)
    open_game
    tile = box("#{cell(spot)} .tile-container")
    @game.reload.instantiate
    @game.board_contents.decrement_tile(*spot)
    @game.save!
    broadcast
    flight = wait_for_flight
    assert_near tile, flight["from"]
    assert_near box(".player-tiles"), flight["to"]
  end

  test "with Animate moves off, or reduced motion, nothing moves" do
    users(:chris).update!(preferences: { "animate_moves" => false })
    open_game
    assert_piece build
    assert_equal 0, page.evaluate_script("window.animated")

    users(:chris).update!(preferences: {})
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    visit game_path(@game)
    assert_selector ".hex.selectable"
    record
    assert_piece build
    assert_equal 0, page.evaluate_script("window.animated")
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end

  test "on a phone a build drops in, and nothing crosses the page" do
    page.driver.browser.manage.window.resize_to(390, 844)
    open_game
    assert_piece build
    assert_operator page.evaluate_script("window.animated"), :>, 0
    assert_empty flights
    assert_settled
  end

  test "builds in quick succession all end up showing" do
    open_game
    hexes = Array.new(3) { build }
    hexes.each { |hex| assert_piece hex }
    assert_settled
  end

  private

  def open_game
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    visit game_path(@game)
    assert_selector ".hex.selectable"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all, minimum: 2
    record
  end

  def build
    hex = @scenario.buildable_cells.first
    @scenario.build_settlement(at: hex)
    broadcast
    hex
  end

  def broadcast = GameBroadcaster.new(Game.find(@game.id)).game_update

  # Notes every animation, and where each flight (a fixed copy on the body) goes from and to.
  def record
    page.execute_script(<<~JS)
      window.animated = 0; window.flights = []
      const real = window.realAnimate ||= Element.prototype.animate
      Element.prototype.animate = function (frames, options) {
        window.animated++
        if (this.parentElement === document.body) {
          const at = frame => { const [x, y] = frame.transform.match(/-?[\\d.]+/g).map(Number); return { x, y } }
          window.flights.push({ from: at(frames[0]), to: at(frames.at(-1)) })
        }
        return real.call(this, frames, options)
      }
    JS
  end

  def flights = page.evaluate_script("window.flights")

  def wait_for_flight
    page.document.synchronize(5, errors: [ Capybara::ElementNotFound ]) { flights.first || raise(Capybara::ElementNotFound) }
  end

  # Where something rests: measured once nothing on the board is moving.
  def box(css)
    page.document.synchronize(5, errors: [ Capybara::ElementNotFound ]) do
      raise Capybara::ElementNotFound if page.evaluate_script("document.getElementById('board').getAnimations({ subtree: true }).some(a => !(a instanceof CSSAnimation))")
    end
    page.evaluate_script("(b => ({ x: b.x, y: b.y }))(document.querySelector('#{css}').getBoundingClientRect())")
  end

  def assert_near(a, b) = %w[x y].each { |axis| assert_in_delta a[axis], b[axis], 2, "#{axis} of #{a} and #{b}" }
  def cell(hex) = "#map-cell-#{hex.join('-')}"
  def assert_piece(hex) = assert_selector("#{cell(hex)} .hex-settlement")

  # No flying copy left behind, and no piece left hidden.
  def assert_settled
    assert_no_selector "body > svg, body > .tile-container", visible: :all
    assert_equal 0, page.evaluate_script("[...document.querySelectorAll('#board [style*=hidden]')].length")
  end
end
