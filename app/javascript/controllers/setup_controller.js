import { Controller } from "@hotwired/stimulus"

// The New Game form's Setup choice: shows the Custom fields, lets each board, goal and task be
// picked once, and has the server redraw the preview after every change.
export default class extends Controller {
  static targets = ["choice", "custom", "taskMode", "taskSlots", "pick"]
  static values = { previewUrl: String }

  connect() { this.sync() }

  change() {
    this.sync()
    const query = new URLSearchParams()
    // Only the setup: the form also holds a CSRF token, which has no place in a URL.
    for (const [name, value] of new FormData(this.element.closest("form"))) {
      if (name.startsWith("game[setup]")) query.append(name, value)
    }
    this.element.querySelector("turbo-frame").src = `${this.previewUrlValue}?${query}`
  }

  sync() {
    const custom = this.choiceTarget.value === "custom"
    this.customTarget.hidden = this.customTarget.disabled = !custom
    const chooseTasks = this.taskModeTarget.value === "choose"
    this.taskSlotsTarget.hidden = this.taskSlotsTarget.disabled = !chooseTasks

    for (const select of this.pickTargets) {
      const taken = this.pickTargets
        .filter(other => other !== select && other.dataset.group === select.dataset.group)
        .map(other => other.value)
      for (const option of select.options) {
        option.disabled = !["", "random"].includes(option.value) && taken.includes(option.value)
      }
      const rotate = select.parentElement.parentElement.querySelector("input[type=checkbox]")
      if (rotate) rotate.disabled = select.value === ""
    }
  }
}
