import { Controller } from "@hotwired/stimulus"

// Rewrites a <time> element in the browser's own time zone.
export default class extends Controller {
  connect() {
    this.element.textContent = new Date(this.element.dateTime).toLocaleString()
  }
}
