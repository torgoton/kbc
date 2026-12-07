import { Controller } from "@hotwired/stimulus"

// The "Push (this device)" column. Ticking a box asks the OS for permission and registers this
// browser; the details travel to the server in hidden fields when the settings form is saved.
export default class extends Controller {
  static targets = ["box", "endpoint", "p256dh", "auth", "message"]
  static values = { key: String }

  connect() {
    if (this.boxTargets.some(box => box.checked)) this.verify()
  }

  toggle(event) {
    if (event.target.checked) this.register()
  }

  async register() {
    this.say("")
    if (!this.supported) return this.refuse("This browser can't receive push notifications.")
    try {
      if (await Notification.requestPermission() !== "granted") {
        return this.refuse("Notifications are blocked in this browser.")
      }
      await navigator.serviceWorker.register("/service-worker")
      const registration = await navigator.serviceWorker.ready
      const subscription = await registration.pushManager.getSubscription() ||
        await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: this.keyValue })
      this.fill(subscription)
    } catch (error) {
      console.error(error)
      this.refuse("Couldn't turn on push in this browser.")
    }
  }

  // Saved choices are only real while the browser still holds the same subscription.
  async verify() {
    const registration = this.supported && await navigator.serviceWorker.getRegistration()
    const subscription = registration && await registration.pushManager.getSubscription()
    if (subscription && Notification.permission === "granted") {
      if (subscription.endpoint === this.endpointTarget.value) return
      this.fill(subscription)
    } else {
      this.refuse("Push is no longer allowed in this browser.")
    }
    this.element.dispatchEvent(new Event("input", { bubbles: true }))
  }

  get supported() {
    return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window
  }

  fill(subscription) {
    const { endpoint, keys } = subscription.toJSON()
    this.endpointTarget.value = endpoint
    this.p256dhTarget.value = keys.p256dh
    this.authTarget.value = keys.auth
  }

  refuse(reason) {
    this.boxTargets.forEach(box => box.checked = false)
    this.say(reason)
  }

  say(text) {
    this.messageTarget.textContent = text
  }
}
