require "application_system_test_case"

class GameSetupSystemTest < ApplicationSystemTestCase
  setup do
    users(:chris).update!(preferences: { "game_defaults" => { "expansions" => %w[nomads crossroads] } })
  end

  def open_form
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    visit new_game_path
    assert_selector ".ng-map .ng-unknown", count: 4
  end

  def pick(name) = find(".ng-name", text: name, exact_text: true).click
  def board(id) = Boards::BoardSection.label(id)
  def quad(index) = find(".ng-quad[data-index='#{index}']")
  def card(kind, text) = find(".ng-slot[data-kind=#{kind}]", text:)
  def form_values = page.evaluate_script("[...new FormData(document.querySelector('form[data-controller=setup]'))].filter(([n]) => /setup..(boards|goals|tasks)/.test(n)).map(e => e.join('='))")

  # Waits for the map's animations to end.
  def settle
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      Promise.allSettled(document.querySelector(".ng-map").getAnimations({ subtree: true }).map(a => a.finished)).then(() => done(true))
    JS
  end

  def press(index, button)
    settle
    page.execute_script("document.querySelector('.ng-map').scrollIntoView({ block: 'center' })") # clear of the bottom bar
    quad(index).hover
    quad(index).find(".ng-#{button}").click
  end

  # A finger, through CDP, on the board but away from where its buttons will be.
  def tap_corner(index)
    x, y = page.evaluate_script("(() => { const b = arguments[0].getBoundingClientRect(); return [b.x + 25, b.y + b.height / 2] })()", quad(index))
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x:, y: } ])
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
  end

  def assert_map(*names)
    [ "Top left", "Top right", "Bottom left", "Bottom right" ].zip(names) do |place, name|
      assert_selector ".ng-quad[aria-label='#{place}: #{name || "random"}']"
    end
  end

  # The terrain of the board on the page, hex by hex.
  def drawn_board
    page.evaluate_script("[...document.querySelectorAll('.quadrant .hex')].map(h => h.className.match(/terrain-[a-z]/)?.[0])")
  end

  test "a table is put together, then played as previewed" do
    open_form
    pick board(2)
    pick board(5)
    assert_map board(2), board(5), nil, nil
    pick board(2) # already there
    pick board(12)
    find(".ng-name", text: board(9), exact_text: true).drag_to(quad(3))
    assert_map board(2), board(5), board(12), board(9)
    pick board(0) # no room
    assert_map board(2), board(5), board(12), board(9)
    assert_selector ".ng-quad .quadrant .hex", count: 400

    upright = drawn_board
    press 0, "flip"
    assert_map "#{board(2)} (rotated)", board(5), board(12), board(9)
    assert_not_equal upright, drawn_board
    2.times { quad(0).find(".ng-flip").click } # the mouse stays put, the boards may still be moving
    assert_map "#{board(2)} (rotated)", board(5), board(12), board(9)
    settle

    pick "Miners"
    pick "Road"
    assert_selector ".ng-slot.filled", count: 2
    previewed = drawn_board
    fill_in "Name (optional)", with: "Friday duel"
    click_on "Create Game"
    assert_text "Friday duel"

    game = Game.last
    assert_equal [ [ 2, 1 ], [ 5, 0 ], [ 12, 0 ], [ 9, 0 ] ], game.setup["boards"]
    game.add_player(users(:paula))
    game.start
    visit game_path(game)
    assert_selector "#game-area"
    assert_equal previewed, drawn_board
    assert_includes game.goals, "miners"
    assert_equal %w[road], game.tasks
  end

  test "boards swap, come off the map, and are replaced" do
    open_form
    pick board(3)
    assert_map board(3), nil, nil, nil
    press 0, "swap-h"
    assert_map nil, board(3), nil, nil
    press 1, "swap-v"
    assert_map nil, nil, nil, board(3)
    assert_no_selector ".ng-quad[data-index='0'] .ng-controls button"

    find(".ng-name", text: board(4), exact_text: true).drag_to(quad(3))
    assert_map nil, nil, nil, board(4)
    assert find("#pool_boards_3").checked?

    press 3, "remove"
    assert_map nil, nil, nil, nil
    assert find("#pool_boards_4").checked?
    assert_empty form_values

    pick board(4)
    find("#pool_boards_4").uncheck
    assert_map nil, nil, nil, nil
  end

  test "an expansion switched off keeps its checks and picks, and can still be picked from" do
    open_form
    pick board(12)
    find("#pool_boards_13").uncheck
    assert_selector ".ng-slot[data-kind=tasks]", text: "?", count: 1 # one per Crossroads board

    track = -> { page.evaluate_script("getComputedStyle(document.getElementById('game_options_expansions_crossroads')).backgroundColor") }
    assert_equal "rgb(242, 207, 74)", track.call
    find("#game_options_expansions_crossroads").uncheck
    assert_selector "[data-key=crossroads] [data-count]", text: "Off"
    assert find("#pool_boards_14").disabled?
    assert_map board(12), nil, nil, nil
    assert_selector ".ng-slot[data-kind=tasks].empty", count: 4 # nothing is drawn from it

    pick "Road"
    card("tasks", "Road")
    pick board(20) # Harvest was never on
    assert_map board(12), board(20), nil, nil
    assert_not find("#game_options_expansions_harvest").checked?

    find("#game_options_expansions_crossroads").check
    assert find("#pool_boards_12").checked?
    assert_not find("#pool_boards_13").checked?
    assert_map board(12), board(20), nil, nil
    find("#game_options_expansions_crossroads").uncheck

    click_on "Create Game"
    assert_text "Game created"
    setup = Game.last.setup
    assert_equal [ [ 12, 0 ], [ 20, 0 ], nil, nil ], setup["boards"]
    assert_equal %w[road], setup["tasks"]
    assert_equal (0..11).to_a, setup["pool"]["boards"]
  end

  test "picks can be removed from the list, also while their expansion is off" do
    open_form
    assert_no_selector ".ng-unpick"
    pick board(20) # Harvest is off
    pick board(3)
    pick "Miners"
    assert_map board(20), board(3), nil, nil
    assert_selector ".ng-unpick", count: 3
    settle

    [ board(20), board(3), "Miners" ].each { |name| find("[aria-label='Remove #{name} from the game']").click }
    assert_map nil, nil, nil, nil
    assert_no_selector ".ng-unpick"
    assert_no_selector ".ng-slot.filled"
    assert find("#pool_boards_20").checked?
    assert find("#pool_boards_3").checked?
    assert_empty form_values
  end

  test "quick clicks all count while the map is still moving" do
    open_form
    names = [ 2, 5, 3, 1 ].map { |id| board(id) }
    points = names.map do |name|
      page.evaluate_script("(() => { const b = arguments[0].getBoundingClientRect(); return [b.x + 20, b.y + b.height / 2] })()", find(".ng-name", text: name, exact_text: true))
    end
    points.each do |x, y|
      %w[mousePressed mouseReleased].each do |type|
        page.driver.browser.execute_cdp("Input.dispatchMouseEvent", type:, x:, y:, button: "left", clickCount: 1)
      end
      sleep 0.05
    end
    assert_map(*names)
  end

  test "All and None check a whole expansion, sparing picks" do
    open_form
    pick board(8)
    within("[data-key=nomads]") { click_on "None" }
    assert_selector "[data-key=nomads] [data-count]", text: "1 of 7"
    assert find("#pool_boards_8").checked?
    assert find("#game_options_nomads_sword").checked?
    assert_map board(8), nil, nil, nil
    within("[data-key=nomads]") { click_on "All" }
    assert_selector "[data-key=nomads] [data-count]", text: "7 of 7"

    within("[data-key=base]") { click_on "None" }
    assert_selector "[data-key=base] [data-count]", text: "0 of 17"
  end

  test "a pool that is too small can't be created" do
    open_form
    %w[nomads crossroads].each { |key| find("#game_options_expansions_#{key}").uncheck }
    (0..4).each { |id| find("#pool_boards_#{id}").uncheck }
    assert_selector ".ng-bar", text: "Pick 1 more board"
    assert_button "Create Game", disabled: true
    pick board(22) # a pick counts, also from an expansion that is off
    assert_button "Create Game", disabled: false
    press 0, "remove"
    assert_button "Create Game", disabled: true
    find("#pool_boards_0").check
    assert_button "Create Game", disabled: false
  end

  test "a preset fills the form, leaving the expansions alone" do
    GamePreset.create!(name: "Lakeside", boards: [ [ 2, 1 ], nil, [ 16, 0 ], nil ], goals: %w[miners knights], tasks: [])
    open_form
    select "Lakeside", from: "Start from"
    assert_map "#{board(2)} (rotated)", nil, board(16), nil
    assert_not find("#game_options_expansions_marshlands").checked?
    assert_selector ".ng-slot[data-kind=goals].filled", count: 2
    assert_not find("#pool_tasks_road").checked?
  end

  test "on a phone, expansions fold and nothing scrolls sideways" do
    open_form
    page.driver.browser.manage.window.resize_to(390, 844)
    assert_no_selector "#pool_boards_8"
    find("[aria-label='Show Nomads']").click
    assert_selector "#pool_boards_8"
    pick board(8)
    pick board(9)
    pick board(10)
    assert_map board(8), board(9), board(10), nil
    settle

    [ 0, 2 ].each do |i|
      page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", quad(i))
      tap_corner(i)
      assert_selector ".ng-quad[data-index='#{i}'] .ng-controls button", count: 4
      boxes = page.evaluate_script("[...arguments[0].querySelectorAll('.ng-controls button')].map(b => { const r = b.getBoundingClientRect(); return [r.left, r.right, r.top, r.bottom] })", quad(i))
      boxes.combination(2) do |a, b|
        assert a[1] <= b[0] || b[1] <= a[0] || a[3] <= b[2] || b[3] <= a[2], "buttons overlap: #{a} #{b}"
      end
    end
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("innerWidth")
  end
end
