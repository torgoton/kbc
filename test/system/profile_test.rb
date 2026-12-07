require "application_system_test_case"

class ProfileTest < ApplicationSystemTestCase
  setup do
    sign_in email_address: "chris@example.com"
    assert_selector "h1", text: "Dashboard"
    visit profile_path
  end

  test "saving settings stays on the page and reports it" do
    page.execute_script("window.notReloaded = true")
    check "Appear offline"
    assert_text "Unsaved changes"
    within("#profile-settings") { click_button "Save" }
    assert_text "✓ Saved"
    assert page.evaluate_script("window.notReloaded")
    assert users(:chris).reload.appear_offline?
  end

  test "a lost connection is reported and the choice is kept" do
    page.driver.browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    check "Appear offline"
    within("#profile-settings") { click_button "Save" }
    assert_text "✗ Could not save"
    assert_checked_field "Appear offline"
  ensure
    page.driver.browser.network_conditions = { offline: false, latency: 0, throughput: -1 }
  end
end
