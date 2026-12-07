// Receives KBC's push notifications. Payload: { title, body, url, suppress_if_visible }.
self.addEventListener("push", (event) => {
  event.waitUntil(show(event.data.json()))
})

async function show({ title, body, url, suppress_if_visible }) {
  // Safari revokes subscriptions that receive a push without showing anything.
  const safari = /Safari/.test(navigator.userAgent) && !/Chrome|Chromium|Edg/.test(navigator.userAgent)
  if (suppress_if_visible && !safari) {
    const windows = await clients.matchAll({ type: "window", includeUncontrolled: true })
    const visible = windows.filter((w) => w.visibilityState === "visible")
    if ((await Promise.all(visible.map(pathOf))).includes(url)) return
  }
  await self.registration.showNotification(title, { body, icon: "/icon.png", data: { url } })
}

// WindowClient.url can be the address the window was first loaded with, not where Turbo has since
// taken it, so ask the page (application.js answers). A window that stays silent gets .url.
function pathOf(client) {
  return new Promise((resolve) => {
    const { port1, port2 } = new MessageChannel()
    const fallback = setTimeout(() => resolve(new URL(client.url).pathname), 500)
    port1.onmessage = ({ data }) => { clearTimeout(fallback); resolve(data) }
    client.postMessage("where", [ port2 ])
  })
}

self.addEventListener("notificationclick", (event) => {
  event.notification.close()
  const { url } = event.notification.data
  event.waitUntil(clients.matchAll({ type: "window", includeUncontrolled: true }).then(async (windows) => {
    const paths = await Promise.all(windows.map(pathOf))
    const open = windows[paths.indexOf(url)]
    return open ? open.focus() : clients.openWindow(url)
  }))
})
