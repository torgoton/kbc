require "application_system_test_case"

class FortTileSystemTest < ApplicationSystemTestCase
  setup do
    @game = games(:game2player)
    @chris = game_players(:chris)

    @game.update!(
      current_action: { "type" => "mandatory" },
      mandatory_count: 0,
      deck: %w[D F G],
      discard: []
    )
    @chris.update!(
      tiles: [
        { "klass" => "FortTile", "from" => "[3, 3]", "used" => false }
      ]
    )
  end

  test "current player can open the Fort warning and activate the tile" do
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"

    visit game_path(@game)

    assert_selector "form[action='#{activate_tile_game_path(@game, tile: "FortTile")}']", visible: false
    page.execute_script("document.querySelector(\"form[action='#{activate_tile_game_path(@game, tile: "FortTile")}']\").requestSubmit()")

    assert_selector "#current-action[data-type='fort']", visible: false
    assert_text "Chris drew a Desert card"
    assert_selector ".side-card .player-card.card-D"
  end

  test "the Fort menu is fully visible in phone landscape" do
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    page.driver.browser.manage.window.resize_to(800, 503) # about 360px of page height

    visit game_path(@game)
    assert_selector ".player-tile-popup"
    page.execute_script("document.querySelector('.player-tile-popup .player-tile').click()")
    assert_selector ".meeple-popup", text: "Draw & Build"

    # The scrolling players column clips its content: every corner must be hittable.
    corners = page.evaluate_script(<<~JS)
      (() => {
        const menu = document.querySelector(".meeple-popup:not(.hidden)");
        const b = menu.getBoundingClientRect();
        return [[b.left + 4, b.top + 4], [b.right - 4, b.top + 4], [b.left + 4, b.bottom - 4], [b.right - 4, b.bottom - 4]]
          .map(([x, y]) => menu.contains(document.elementFromPoint(x, y)));
      })()
    JS
    assert_equal [ true ] * 4, corners
  end
end
