require "application_system_test_case"

# Every way a click changes the board, played in the browser: each goes through TurnEngine's action
# frame and place_piece / remove_piece / move_piece. Games are set up with GameScenario and played
# as its players.
class BoardMutationSystemTest < ApplicationSystemTestCase
  # A cache that keeps what was sent, so after the first board the page gets only the changed hexes
  # (the test environment's null store would send the whole board every time); and caching on, so
  # hexes are drawn from the memo as in production.
  setup do
    @cache = Rails.cache
    @caching = ActionController::Base.perform_caching
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    ActionController::Base.perform_caching = true
  end
  teardown do
    Rails.cache = @cache
    ActionController::Base.perform_caching = @caching
  end

  def play_as(scenario, order)
    @game = scenario.game
    sign_in(email_address: "scenario-#{@game.id}-p#{order}@example.com")
    assert_selector "h1", text: "Dashboard"
    visit game_path(@game)
  end

  # Wait for the hex to be highlighted first: broadcasts re-render the board and drop early clicks.
  def click_hex(row, col)
    assert_selector "#map-cell-#{row}-#{col}.selectable"
    page.execute_script(<<~JS)
      document.getElementById("build_row").value = #{row};
      document.getElementById("build_col").value = #{col};
      document.getElementById("action_submit").click();
    JS
  end

  # After a click, waits for the re-render: the hex stops being highlighted once the server has applied it.
  def assert_settled(row, col) = assert_no_selector("#map-cell-#{row}-#{col}.selectable")

  # Submits the first matching form (two copies of a tile give two).
  def submit(selector)
    assert_selector(selector, visible: false, minimum: 1)
    page.execute_script("document.querySelector(\"#{selector}\").requestSubmit()")
  end

  def activate_tile(type)
    submit("form[action='#{select_action_game_path(@game)}']")
    assert_selector "#current-action[data-type='#{type}']", visible: false
  end

  def undo = submit("form.undo-form")

  # Waits for the highlighted hexes: right after a click the page may still show the old ones.
  def buildable_cells
    JSON.parse(find("#current-action:not([data-buildable='[]'])", visible: false)[:"data-buildable"])
  end

  def board
    @game.reload.instantiate
    @game.board_contents
  end
  def player(order) = @game.game_players.reload.find { |gp| gp.order == order }

  test "a mandatory build, then undo" do
    s = GameScenario.new(hands: { 0 => "G" })
    play_as(s, 0)
    spot = buildable_cells.first

    click_hex(*spot)
    assert_text "built a settlement on Grass at [#{spot[0]}, #{spot[1]}]"
    assert_equal 0, board.player_at(*spot)
    assert_equal Game::SETTLEMENTS_PER_PLAYER - 1, player(0).settlements_remaining

    undo
    assert_no_text "built a settlement on Grass"
    assert_nil board.player_at(*spot)
    assert_equal Game::SETTLEMENTS_PER_PLAYER, player(0).settlements_remaining
    assert_equal Game::MANDATORY_COUNT, @game.mandatory_count
  end

  test "a City Hall takes its whole cluster and claims the Mayor of its row" do
    cluster = [ [ 1, 5 ], [ 1, 4 ], [ 1, 6 ], [ 0, 5 ], [ 0, 6 ], [ 2, 5 ], [ 2, 6 ] ]
    s = GameScenario.new(goals: [ "mayors" ])
    s.place_settlement(0, at: [ 1, 3 ]) # with the cluster's 3 hexes in row 1: a Mayor
    s.give_tile(0, "CityHallTile", from: [ 0, 0 ])
    s.give_city_halls(0, 1)
    play_as(s, 0)

    activate_tile("cityhall")
    click_hex(1, 5)
    assert_text "placed their City Hall at [1, 5]"
    assert_text "claims Mayor of row 1"
    assert_settled(1, 5)
    assert cluster.all? { |hex| board.city_hall_at?(*hex) }
    assert_equal 0, player(0).city_halls_remaining
  end

  test "a Barracks warrior is placed, then removed with the popup" do
    s = GameScenario.new
    s.give_tile(0, "BarracksTile", from: [ 0, 0 ])
    s.give_tile(0, "BarracksTile", from: [ 0, 1 ])
    s.place_settlement(0, at: [ 1, 1 ]) # a warrior goes next to a settlement
    s.give_warriors(0, 1)
    play_as(s, 0)

    activate_tile("barracks")
    spot = buildable_cells.first
    click_hex(*spot)
    assert_text "placed a warrior at [#{spot[0]}, #{spot[1]}]"
    assert_equal "warrior", board.meeple_at(*spot)
    assert_equal 0, player(0).warriors_remaining

    activate_tile("barracks")
    submit("form[action='#{remove_meeple_game_path(@game)}']")
    assert_text "removed a warrior from [#{spot[0]}, #{spot[1]}]"
    assert_nil board.player_at(*spot)
    assert_equal 1, player(0).warriors_remaining
  end

  test "a wagon is picked up with the popup, moved two steps, and the last step undone" do
    s = GameScenario.new(hands: { 0 => "G", 1 => "D" })
    s.give_tile(0, "WagonTile", from: [ 0, 0 ])
    start = s.empty_hexes("G", 1).first
    s.place_wagon(0, at: start)
    play_as(s, 0)

    activate_tile("wagon")
    submit("form[action='#{select_meeple_game_path(@game)}']")
    assert_text "selected their wagon at [#{start[0]}, #{start[1]}]"
    first = buildable_cells.first
    click_hex(*first)
    assert_text "moved their wagon to [#{first[0]}, #{first[1]}]"
    assert_settled(*first)
    second = (buildable_cells - [ start ]).first
    click_hex(*second)
    assert_text "moved their wagon to [#{second[0]}, #{second[1]}]"
    assert_settled(*second)
    assert_equal "wagon", board.meeple_at(*second)

    undo
    assert_no_text "moved their wagon to [#{second[0]}, #{second[1]}]"
    assert_selector "#map-cell-#{second[0]}-#{second[1]}.selectable"
    assert_equal "wagon", board.meeple_at(*first)
    assert_nil board.player_at(*second)
  end

  test "the Sword removes an opponent's settlement back to their supply" do
    s = GameScenario.new
    target = s.empty_hexes("G", 1).first
    s.place_settlement(1, at: target)
    s.give_tile(0, "SwordTile", from: [ 0, 0 ])
    supply_before = s.settlements_remaining(1)
    play_as(s, 0)

    activate_tile("sword")
    click_hex(*target)
    assert_text "removed a settlement of scenario-#{@game.id}-p1 from [#{target[0]}, #{target[1]}]"
    assert_nil board.player_at(*target)
    assert_equal supply_before + 1, player(1).settlements_remaining
  end

  test "the Temple sets a settlement aside" do
    s = GameScenario.new
    spot = s.empty_hexes("G", 1).first
    s.place_settlement(0, at: spot)
    s.give_tile(0, "TempleTile", from: [ 0, 0 ])
    play_as(s, 0)

    activate_tile("temple")
    click_hex(*spot)
    assert_text "set aside a settlement from [#{spot[0]}, #{spot[1]}]"
    assert_nil board.player_at(*spot)
    assert_equal 1, player(0).set_aside_settlements_count
  end

  test "hexes stay highlighted when the browser repaints slowly" do
    s = GameScenario.new
    spot = s.empty_hexes("G", 1).first
    s.place_settlement(0, at: spot)
    s.give_tile(0, "TempleTile", from: [ 0, 0 ])
    play_as(s, 0)
    # Turbo waits for a frame before swapping in a broadcast; a busy browser takes longer than 50ms.
    page.execute_script("window.requestAnimationFrame = (cb) => setTimeout(cb, 200)")

    activate_tile("temple")
    assert_selector "#map-cell-#{spot[0]}-#{spot[1]}.selectable"
  end

  test "emptying a location lets the Canoe holder build once the mover confirms" do
    s = GameScenario.new(hands: { 0 => "G", 1 => "D" })
    grass = s.empty_hexes("G", 1).first
    tile_hex = s.neighbors(grass).find { |n| s.owner_at(n).nil? && Tiles::Tile::BUILDABLE_TERRAIN.include?(s.terrain_at(n)) }
    s.place_tile("BazaarTile", at: tile_hex, qty: 1)
    s.give_tile(1, "CanoeTile", from: [ 0, 0 ])
    play_as(s, 0)

    click_hex(*grass) # takes the location's last tile
    submit("form[action='#{confirm_canoe_game_path(@game)}']")
    assert_no_selector "form[action='#{confirm_canoe_game_path(@game)}']"

    using_session(:canoe_holder) do
      play_as(s, 1)
      assert_selector "form[action='#{skip_canoe_game_path(@game)}']"
      spot = buildable_cells.first
      click_hex(*spot)
      assert_text "scenario-#{@game.id}-p1 built a settlement"
      assert_equal 1, board.player_at(*spot)
      assert %w[W B].include?(board.terrain_at(*spot))
      assert_equal Game::SETTLEMENTS_PER_PLAYER - 1, player(1).settlements_remaining
    end
  end

  test "a Silo round builds three settlements and the game ends" do
    s = GameScenario.new(boards: GameScenario::HARVEST_BOARDS)
    s.place_settlement(0, at: [ 7, 3 ]) # next to board 20's Silo at [7, 4]
    s.finish_final_round
    supply_before = s.settlements_remaining(0)
    play_as(s, 0)

    submit("form[action='#{silo_choice_game_path(s.game, mode: "build")}']")
    assert_selector "#current-action[data-type='silo']", visible: false
    built = 3.times.map do |i|
      spot = buildable_cells.first
      click_hex(*spot)
      assert_text(/built a settlement on \w+ at \[#{spot[0]}, #{spot[1]}\]/)
      assert_settled(*spot)
      assert_equal 0, board.player_at(*spot), "Silo build #{i + 1}"
      spot
    end
    assert_equal 3, built.uniq.size
    assert_equal supply_before - 3, player(0).settlements_remaining

    submit("form[action='#{end_turn_game_path(@game)}']")
    assert_text "Game over!"
    assert_equal "completed", @game.reload.state
  end

  test "the Volcano removes a third of the player's pieces, then the next player's turn" do
    s = GameScenario.new
    s.game.update!(decree: { "name" => "volcano", "hex" => [ 0, 0 ] })
    [ [ 1, 1 ], [ 1, 2 ], [ 1, 3 ], [ 1, 4 ] ].each { |cell| s.place_settlement(0, at: cell) } # 4: remove 2
    s.place_settlement(1, at: [ 2, 1 ])
    s.finish_final_round
    supply_before = s.settlements_remaining(0)
    play_as(s, 0)

    click_hex(1, 1)
    assert_text "removed a settlement from [1, 1] (Volcano)"
    assert_settled(1, 1)
    click_hex(1, 2)
    assert_text "removed a settlement from [1, 2] (Volcano)"
    assert_settled(1, 2)
    assert_nil board.player_at(1, 1)
    assert_nil board.player_at(1, 2)
    assert_equal 0, board.player_at(1, 3)
    assert_equal supply_before, player(0).settlements_remaining

    submit("form[action='#{end_turn_game_path(@game)}']")
    assert_text "Volcano: scenario-#{@game.id}-p1 must remove 1 more piece"
    assert_equal 1, @game.reload.current_player.order
    assert_equal({ "type" => "volcano", "remaining" => 1 }, @game.current_action)
  end
end
