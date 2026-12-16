import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["popup"]

  connect() {
    this._closeHandler = (event) => {
      if (!this.element.contains(event.target)) {
        this._hide()
      }
    }
    document.addEventListener("click", this._closeHandler)
  }

  disconnect() {
    document.removeEventListener("click", this._closeHandler)
  }

  toggle(event) {
    const hex = this.element.closest(".hex")
    if (hex && !hex.classList.contains("selectable")) return
    event.stopPropagation()
    const hidden = this.popupTarget.classList.toggle("hidden")
    // Player tiles sit in a scrolling column. Not for hexes: it would scroll the board.
    if (!hidden && !hex) this.popupTarget.scrollIntoView({ block: "nearest" })
  }

  cancel(event) {
    event.preventDefault()
    event.stopPropagation()
    this._hide()
  }

  _hide() {
    if (this.hasPopupTarget) {
      this.popupTarget.classList.add("hidden")
    }
  }
}
