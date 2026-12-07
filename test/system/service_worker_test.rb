require "application_system_test_case"

# Browsers can report the address a window was first loaded with, even after Turbo has moved it
# elsewhere. Runs the real worker script against stand-in windows that do that.
class ServiceWorkerTest < ApplicationSystemTestCase
  setup do
    sign_in email_address: "chris@example.com"
    assert_selector "h1", text: "Dashboard"
  end

  # One visible window: loaded at `loaded`, now showing `shown`.
  def run_worker(event, loaded:, shown:)
    page.evaluate_async_script(<<~JS, event, loaded, shown)
      const [ type, loaded, shown, done ] = arguments
      fetch("/service-worker").then((r) => r.text()).then(async (source) => {
        const log = [], handlers = {}
        const client = { visibilityState: "visible", url: location.origin + loaded,
          postMessage: (_, ports) => ports[0].postMessage(shown),
          focus: async () => { log.push("focus") } }
        const self = { addEventListener: (name, handler) => { handlers[name] = handler },
          registration: { showNotification: async () => { log.push("notify") } } }
        const clients = { matchAll: async () => [ client ], openWindow: async () => { log.push("open") } }
        new Function("self", "clients", source)(self, clients)
        const payload = { title: "Your turn", url: "/games/1", suppress_if_visible: true }
        let finished
        handlers[type]({ waitUntil: (promise) => { finished = promise },
          data: { json: () => payload }, notification: { close() {}, data: payload } })
        await finished
        done(log)
      })
    JS
  end

  test "no popup for a game the window has since moved to" do
    assert_equal [], run_worker("push", loaded: "/dashboard", shown: "/games/1")
  end

  test "popup for a game the window has since left" do
    assert_equal [ "notify" ], run_worker("push", loaded: "/games/1", shown: "/dashboard")
  end

  test "clicking focuses the window showing the game" do
    assert_equal [ "focus" ], run_worker("notificationclick", loaded: "/dashboard", shown: "/games/1")
  end

  test "the page tells the worker where it is now" do
    visit profile_path
    assert_selector "h1", text: "Profile"
    answer = page.evaluate_async_script(<<~JS)
      const done = arguments[0], channel = new MessageChannel()
      channel.port1.onmessage = (event) => done(event.data)
      setTimeout(() => done("no answer"), 2000)
      navigator.serviceWorker.dispatchEvent(new MessageEvent("message", { data: "where", ports: [ channel.port2 ] }))
    JS
    assert_equal "/profile", answer
  end
end
