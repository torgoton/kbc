require "application_system_test_case"

class ProfileTest < ApplicationSystemTestCase
  setup do
    sign_in email_address: "chris@example.com"
    assert_selector "h1", text: "Dashboard"
    visit profile_path
    wait_for_form_controllers
  end

  test "saving settings stays on the page and reports it" do
    page.execute_script("window.notReloaded = true")
    tick "Appear offline"
    assert_text "Unsaved changes"
    save "#profile-settings"
    assert_text "✓ Saved"
    assert page.evaluate_script("window.notReloaded")
    assert users(:chris).reload.appear_offline?
  end

  test "a lost connection is reported and the choice is kept" do
    page.driver.browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    tick "Appear offline"
    save "#profile-settings"
    assert_text "✗ Could not save"
    assert_checked_field "Appear offline"
  ensure
    page.driver.browser.network_conditions = { offline: false, latency: 0, throughput: -1 }
  end

  test "changing the password reports success and clears the fields" do
    set_field find_field("Current password"), "password"
    set_field find_field("New password"), "newsecret"
    set_field find_field("Confirm new password"), "newsecret"
    save "#profile-password"
    within("#profile-password") { assert_text "✓ Saved" }
    assert_field "Current password", with: ""
    assert_field "New password", with: ""
  end

  private

  # Controllers are imported after the page renders; acting before they connect proves nothing.
  def wait_for_form_controllers
    ready = "!!window.Stimulus && [...document.querySelectorAll('[data-controller=save-status]')]" \
            ".every(form => Stimulus.getControllerForElementAndIdentifier(form, 'save-status'))"
    Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until page.evaluate_script(ready) }
  end

  def tick(label)
    page.execute_script("arguments[0].click()", find_field(label))
  end

  # requestSubmit, as in sign_in: native clicks are flaky in this headless browser (#265).
  def save(section)
    submit_form first("#{section} form")
  end
end
