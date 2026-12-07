// Receives KBC's push notifications. Payload: { title, body, url, suppress_if_visible }.
self.addEventListener("push", (event) => {
  event.waitUntil(show(event.data.json()))
})

async function show({ title, body, url, suppress_if_visible }) {
  // Safari revokes subscriptions that receive a push without showing anything.
  const safari = /Safari/.test(navigator.userAgent) && !/Chrome|Chromium|Edg/.test(navigator.userAgent)
  if (suppress_if_visible && !safari) {
    const windows = await clients.matchAll({ type: "window", includeUncontrolled: true })
    if (windows.some((w) => w.visibilityState === "visible" && new URL(w.url).pathname === url)) return
  }
  await self.registration.showNotification(title, { body, icon: "/icon.png", data: { url } })
}

self.addEventListener("notificationclick", (event) => {
  event.notification.close()
  const { url } = event.notification.data
  event.waitUntil(clients.matchAll({ type: "window", includeUncontrolled: true }).then((windows) => {
    const open = windows.find((w) => new URL(w.url).pathname === url)
    return open ? open.focus() : clients.openWindow(url)
  }))
})
