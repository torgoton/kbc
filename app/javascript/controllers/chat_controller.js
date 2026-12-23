import { Controller } from "@hotwired/stimulus"

const MINIMIZED_KEY = "kbc_chat_minimized"
const CHAT_FLEX_KEY = "kbc_chat_flex"
const PANES = ["log", "chat", "notes"] // element ids, top to bottom
// Keep in step with the phone @media block in game_board.css.
export const PHONE = "(max-width: 600px), (max-height: 500px)"

export default class extends Controller {
  static targets = ["log", "divider", "panel", "messages", "composer", "input", "badge"]

  connect() {
    this.unreadCount = 0
    this._pendingChatMessages = 0
    this._restoreMinimized()
    this._restoreSplit()
    this._scheduleCloseTimer()

    this._streamHandler = (event) => {
      if (event.target?.target !== "chat-messages") return
      this._pendingChatMessages += 1
      clearTimeout(this._streamDebounce)
      this._streamDebounce = setTimeout(() => this._onStreamSettled(), 50)
    }
    document.addEventListener("turbo:before-stream-render", this._streamHandler)
  }

  disconnect() {
    document.removeEventListener("turbo:before-stream-render", this._streamHandler)
    clearTimeout(this._streamDebounce)
    clearTimeout(this._closeTimer)
  }

  toggleMinimize() {
    const minimized = this.panelTarget.classList.toggle("minimized")
    localStorage.setItem(MINIMIZED_KEY, minimized)
    if (!minimized) this._clearBadge()
  }

  clearInput() {
    if (this.hasInputTarget) this.inputTarget.value = ""
  }

  // A divider trades height between the pane below it and the nearest open pane above it.
  startDrag(event) {
    event.preventDefault()
    const container = this.element
    const below = event.currentTarget.nextElementSibling
    let above = event.currentTarget.previousElementSibling
    while (above && (!PANES.includes(above.id) || above.classList.contains("minimized"))) {
      above = above.previousElementSibling
    }
    if (!above || below.classList.contains("minimized")) return

    // Every open pane's share becomes its height, so that they are all in the same unit.
    const open = [...container.children].filter(el => PANES.includes(el.id) && !el.classList.contains("minimized"))
    const heights = open.map(el => el.offsetHeight)
    const setFlex = (pane, height) => container.style.setProperty(`--${pane.id}-flex`, height)
    open.forEach((pane, i) => setFlex(pane, heights[i]))

    const startY = event.clientY
    const start = above.offsetHeight
    const total = start + below.offsetHeight
    const onMove = (moveEvent) => {
      const height = Math.min(Math.max(start + moveEvent.clientY - startY, 40), total - 40)
      setFlex(above, height)
      setFlex(below, total - height)
    }
    const onUp = () => {
      document.removeEventListener("pointermove", onMove)
      document.removeEventListener("pointerup", onUp)
      localStorage.setItem(CHAT_FLEX_KEY, JSON.stringify(Object.fromEntries(
        PANES.map(id => [id, container.style.getPropertyValue(`--${id}-flex`)])
      )))
    }
    document.addEventListener("pointermove", onMove)
    document.addEventListener("pointerup", onUp)
  }

  _restoreMinimized() {
    if (localStorage.getItem(MINIMIZED_KEY) === "true") {
      this.panelTarget.classList.add("minimized")
    }
  }

  _restoreSplit() {
    const saved = localStorage.getItem(CHAT_FLEX_KEY)
    if (!saved) return
    try {
      const split = JSON.parse(saved)
      for (const id of PANES) {
        if (split[id]) this.element.style.setProperty(`--${id}-flex`, split[id])
      }
    } catch (e) {
      // ponytail: malformed localStorage value, fall back to default split
    }
  }

  _onStreamSettled() {
    const newMessages = this._pendingChatMessages
    this._pendingChatMessages = 0
    if (newMessages === 0) return

    if (this.hasMessagesTarget) {
      this.messagesTarget.scrollTop = this.messagesTarget.scrollHeight
    }
    if (this._chatHidden()) {
      this.unreadCount += newMessages
      this._showBadge()
    }
  }

  // On phones the log and chat sit in a slide-in panel that is closed by default.
  _closedOnPhone() {
    return matchMedia(PHONE).matches && !document.getElementById("game-area")?.classList.contains("log-open")
  }

  // Called when the 💬 toggle (gameboard.js) opens the panel, and when the notes are collapsed.
  panelOpened() {
    if (!this._chatHidden()) this._clearBadge()
  }

  // Minimized, in a closed panel, or covered by the notes (which take over a phone's panel).
  _chatHidden() {
    return this.panelTarget.classList.contains("minimized") || this._closedOnPhone() || this.panelTarget.offsetParent === null
  }

  _showBadge() {
    for (const badge of this._badges()) {
      badge.textContent = this.unreadCount
      badge.classList.remove("hidden")
    }
  }

  _clearBadge() {
    this.unreadCount = 0
    for (const badge of this._badges()) badge.classList.add("hidden")
  }

  // The chat header's badge, plus the phone toggle's in the top bar (outside this controller).
  _badges() {
    return [ this.hasBadgeTarget && this.badgeTarget, document.getElementById("log-toggle-badge") ].filter(Boolean)
  }

  _scheduleCloseTimer() {
    if (!this.hasComposerTarget) return
    const closeAt = this.composerTarget.dataset.chatCloseAt
    if (!closeAt) return
    const delay = Math.max(0, closeAt * 1000 - Date.now())
    this._closeTimer = setTimeout(() => {
      this.composerTarget.innerHTML = '<p class="chat-closed-note">Chat closed</p>'
    }, delay)
  }
}
