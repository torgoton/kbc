require "application_system_test_case"

class GameNotesTest < ApplicationSystemTestCase
  setup do
    @game = games(:game2player)
    @chris = game_players(:chris)
  end

  test "notes start minimized, save on blur, and come back after a reload" do
    open_game
    assert_selector "#notes.minimized"
    toggle_notes
    type "take the harbor"
    page.execute_script("document.querySelector('#notes textarea').blur()")

    assert_selector "#notes output", text: "Saved"
    assert_equal "take the harbor", @chris.reload.notes
    visit game_path(@game)
    assert_no_selector "#notes.minimized"
    assert_equal "take the harbor", find("#notes textarea").value
  end

  test "notes save after inactivity without a blur" do
    open_game
    toggle_notes
    type "idle"

    assert_selector "#notes output", text: "Saved"
    assert_equal "idle", @chris.reload.notes
  end

  test "leaving the page before the idle delay still saves" do
    open_game
    toggle_notes
    type "in a hurry"
    visit dashboard_path

    assert_selector "h1", text: "Dashboard"
    assert_eventually { @chris.reload.notes == "in a hurry" }
  end

  test "notes open at a usable height over an older saved split" do
    open_game
    page.execute_script(%(localStorage.setItem("kbc_chat_flex", '{"log":"400","chat":"300"}')))
    visit game_path(@game)
    toggle_notes

    assert_operator height("#notes"), :>, 100
  end

  test "dragging the lower divider resizes chat and notes" do
    open_game
    toggle_notes
    chat, notes = height("#chat"), height("#notes")
    divider = find(".notes-divider").native
    page.driver.browser.action.click_and_hold(divider).move_by(0, -60).release.perform

    assert_in_delta chat - 60, height("#chat"), 8
    assert_in_delta notes + 60, height("#notes"), 8
  end

  test "on a phone notes take over the panel and chat counts as unread" do
    page.driver.browser.manage.window.resize_to(390, 844)
    open_game
    find("#log-toggle").click
    toggle_notes

    assert_no_selector "#log"
    assert_no_selector "#chat"
    ChatMessage.create!(game: @game, game_player: @chris, body: "hello there")
    assert_selector "#log-toggle-badge", text: "1"

    toggle_notes
    assert_selector "#log"
    assert_selector "#chat"
    assert_no_selector "#log-toggle-badge"
  end

  test "leaving while an earlier save is stuck still saves the latest text" do
    open_game
    toggle_notes
    page.execute_script(<<~JS)
      const real = window.fetch
      let stuck = false
      window.fetch = (...args) => {
        if (stuck) return real(...args)
        stuck = true
        return new Promise(() => {})
      }
    JS
    type "one"
    page.execute_script("document.querySelector('#notes textarea').blur()")
    type " two"
    page.execute_script("document.querySelector('#notes textarea').blur()")
    visit dashboard_path

    assert_selector "h1", text: "Dashboard"
    assert_eventually { @chris.reload.notes == "one two" }
  end

  test "on a phone notes start minimized again after a reload, so chat is what opens" do
    page.driver.browser.manage.window.resize_to(390, 844)
    open_game
    find("#log-toggle").click
    toggle_notes
    visit game_path(@game)
    find("#log-toggle").click

    assert_selector "#notes.minimized"
    assert_selector "#chat"
  end

  private

  def open_game
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    visit game_path(@game)
    page.execute_script("window.localStorage.clear()")
    visit game_path(@game)
  end

  def toggle_notes = find("#notes .chat-minimize-btn").click

  def type(text) = find("#notes textarea").send_keys(text)

  def height(selector) = page.evaluate_script("document.querySelector('#{selector}').offsetHeight")

  def assert_eventually
    20.times do
      return pass if yield
      sleep 0.1
    end
    flunk "condition never became true"
  end
end
