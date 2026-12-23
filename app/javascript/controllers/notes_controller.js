import { Controller } from "@hotwired/stimulus"

const MINIMIZED_KEY = "kbc_notes_minimized"
const IDLE_MS = 2000

// The player's private notes: autosaved after a pause, on blur and on leaving. Last write wins.
export default class extends Controller {
  static targets = ["text", "status"]
  static values = { url: String }

  connect() {
    if (localStorage.getItem(MINIMIZED_KEY) === "false") this.element.classList.remove("minimized")
    this.sent = this.textTarget.value
    this.queue = Promise.resolve()
    this._leave = () => this.save({ leaving: true })
    window.addEventListener("pagehide", this._leave)
  }

  disconnect() {
    window.removeEventListener("pagehide", this._leave)
    this.save()
  }

  toggle() {
    const minimized = this.element.classList.toggle("minimized")
    localStorage.setItem(MINIMIZED_KEY, minimized)
    if (minimized) this.dispatch("collapsed")
  }

  changed() {
    this.statusTarget.textContent = ""
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.save(), IDLE_MS)
  }

  // Saves queue up so an older one can't land after a newer one. A page being left has no time to
  // wait its turn.
  save({ leaving = false } = {}) {
    clearTimeout(this.timer)
    const notes = this.textTarget.value
    if (notes === this.sent) return
    this.sent = notes
    this.queue = leaving ? this._send(notes) : this.queue.then(() => this._send(notes))
  }

  async _send(notes) {
    try {
      const response = await fetch(this.urlValue, {
        method: "PATCH",
        keepalive: true,
        redirect: "manual", // an expired session redirects to sign-in, which is not a save
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content
        },
        body: JSON.stringify({ notes })
      })
      if (response.status !== 204) throw new Error(response.status)
      this.statusTarget.textContent = "Saved"
    } catch {
      this.sent = null // try again on the next edit or blur
      this.statusTarget.textContent = "Could not save"
    }
  }
}
