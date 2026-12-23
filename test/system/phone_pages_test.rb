require "application_system_test_case"

# The ordinary pages fit a phone. The body hides sideways overflow, so whatever sticks out can't be reached.
class PhonePagesTest < ApplicationSystemTestCase
  # What sticks out of the screen (and isn't in something that scrolls), or is too small to tap.
  # clientWidth, as a phone's innerWidth grows with what sticks out.
  PROBLEMS = <<~JS
    [...document.querySelectorAll("body *")].filter(e => {
      const box = e.getBoundingClientRect()
      if (!box.width || !box.height || e.closest("#fancy-background, trix-toolbar")) return false
      for (let p = e.parentElement; p !== document.body; p = p.parentElement) if (getComputedStyle(p).overflowX === "auto") return false
      return box.right > document.documentElement.clientWidth + 1 || (e.matches(".dashboard-box button, .fancy-box [type=submit], select, input[type=password]") && box.height < 44)
    }).map(e => e.outerHTML.slice(0, 120))
  JS

  test "nothing is cut off or too small to tap" do
    users(:chris).update!(handle: "ARatherLongHandle")
    Rating::CONFIG[:provisional_games].times do |i|
      game = Game.create!(state: "completed", completed_at: i.days.ago, scores: { "0" => { "total" => 60 + i }, "1" => { "total" => 50 } })
      %i[chris paula].each_with_index { |user, order| GamePlayer.create!(game:, player: users(user), order:, rating_after: 1500 + i) }
    end
    table = Game.create!(state: "waiting", options: { "expansions" => Game::EXPANSIONS.keys })
    GamePlayer.create!(game: table, player: users(:paula), order: 0)
    phone

    [ root_path, new_session_path, new_user_path, new_password_path, edit_password_path(users(:chris).password_reset_token) ].each { |path| assert_fits path }
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"
    [ dashboard_path, profile_path, statistics_path, game_path(table), announcements_path, credits_path, admin_path ].each { |path| assert_fits path }
  end

  private

  # Chrome's window can't get this narrow by itself.
  def phone
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 1, mobile: true)
  end

  def assert_fits(path)
    visit path
    assert_current_path path
    assert_selector ".dashboard-box, .fancy-box"
    assert_empty page.evaluate_script(PROBLEMS), path
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }
end
