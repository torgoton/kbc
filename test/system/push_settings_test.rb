require "application_system_test_case"

# Headless Chrome can't answer a real permission prompt, so the browser's push APIs are stood in
# for; everything from the checkbox to the saved subscription is real.
class PushSettingsTest < ApplicationSystemTestCase
  CHAT_PUSH = "input[aria-label='Chat message: push']"

  setup do
    @key = ENV["VAPID_PUBLIC_KEY"]
    ENV["VAPID_PUBLIC_KEY"] = "BPublicKey"
    sign_in email_address: "chris@example.com"
    assert_selector "h1", text: "Dashboard"
    visit profile_path
    ready = "!!window.Stimulus && !!document.querySelector('[data-controller=push]') && " \
            "!!Stimulus.getControllerForElementAndIdentifier(document.querySelector('[data-controller=push]'), 'push')"
    Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until page.evaluate_script(ready) }
  end

  teardown { ENV["VAPID_PUBLIC_KEY"] = @key }

  def stand_in_browser(permission:)
    page.execute_script(<<~JS, permission)
      const subscription = { endpoint: "https://web.push.apple.com/abc",
        toJSON: () => ({ endpoint: "https://web.push.apple.com/abc", keys: { p256dh: "k", auth: "a" } }) }
      const registration = { pushManager: { getSubscription: async () => null, subscribe: async () => subscription } }
      const answer = arguments[0]
      Notification.requestPermission = async () => answer
      Object.defineProperty(navigator, "serviceWorker", { configurable: true,
        value: { register: async () => registration, ready: Promise.resolve(registration), getRegistration: async () => registration } })
    JS
  end

  def tick_chat_push
    page.execute_script("arguments[0].click()", find(CHAT_PUSH))
  end

  test "allowing notifications registers this browser on save" do
    stand_in_browser permission: "granted"
    tick_chat_push
    assert_field "push_endpoint", type: "hidden", with: "https://web.push.apple.com/abc"
    submit_form first("#profile-settings form")
    assert_text "✓ Saved"
    assert_equal [ "chat" ], users(:chris).push_subscriptions.sole.events
  end

  test "blocking notifications unticks the box and says why" do
    stand_in_browser permission: "denied"
    tick_chat_push
    assert_text "Notifications are blocked in this browser."
    assert_selector "#{CHAT_PUSH}:not(:checked)"
  end
end
