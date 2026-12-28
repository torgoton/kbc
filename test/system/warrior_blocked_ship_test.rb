require "application_system_test_case"

class WarriorBlockedShipSystemTest < ApplicationSystemTestCase
  test "a ship next to a warrior can be picked up with real clicks and moved away" do
    s = GameScenario.new
    s.give_tile(0, "LighthouseTile", from: [ 0, 0 ])
    water = s.empty_hexes("W", 100)
    start, away, warrior = water.filter_map { |from|
      next if from[0] > 17 # leave a row below for the popup to overlap
      to = (s.neighbors(from) & water).first
      next unless to
      w = (s.neighbors(from) - s.neighbors(to) - [ to ]).find { |n| s.owner_at(n).nil? }
      [ from, to, w ] if w
    }.first
    s.place_ship(0, at: start)
    s.place_warrior(1, at: warrior)
    game = s.game
    sign_in(email_address: "scenario-#{game.id}-p0@example.com")
    assert_selector "h1", text: "Dashboard"
    visit game_path(game)

    assert_selector "form[action='#{select_action_game_path(game)}']", visible: false
    page.execute_script("document.querySelector(\"form[action='#{select_action_game_path(game)}']\").requestSubmit()")
    assert_selector "#current-action[data-type='lighthouse']", visible: false
    hex = "#map-cell-#{start[0]}-#{start[1]}"
    assert_selector "#{hex}.warrior-blocked.selectable"
    find("#{hex} [data-controller='meeple-popup'] > :first-child").click
    within(hex) { click_button "Move" }
    assert_text "selected their ship"

    assert_selector "#map-cell-#{away[0]}-#{away[1]}.selectable"
    find("#map-cell-#{away[0]}-#{away[1]}").click
    assert_text "moved their ship to [#{away[0]}, #{away[1]}]"
  end
end
