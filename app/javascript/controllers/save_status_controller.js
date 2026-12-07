import { Controller } from "@hotwired/stimulus"

// The status line beside a profile form's Save button. Success and validation errors arrive
// from the server as a Turbo Stream; this covers the states before and without that answer.
export default class extends Controller {
  static targets = ["status"]

  dirty() { this.show("Unsaved changes") }

  saving() { this.show("Saving…") }

  // Never leave a password sitting in the form after it has been changed. (Not form.reset():
  // that would also wipe the status <output>.)
  done(event) {
    if (!event.detail.success) return
    this.element.querySelectorAll("input[type=password]").forEach(input => input.value = "")
  }

  // Anything but a Turbo Stream (error page, sign-in redirect) must not replace the page.
  check(event) {
    const type = event.detail.fetchResponse.contentType || ""
    if (type.startsWith("text/vnd.turbo-stream.html")) return
    event.preventDefault()
    this.failed()
  }

  failed() { this.show("✗ Could not save", "save-error") }

  show(text, className = "") {
    this.statusTarget.textContent = text
    this.statusTarget.className = className
  }
}
