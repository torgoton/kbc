import { Controller } from "@hotwired/stimulus"

const MINIMIZED_KEY = "kbc_chat_minimized"
const CHAT_FLEX_KEY = "kbc_chat_flex"
// Keep in step with the phone @media block in game_board.css.
const PHONE = "(max-width: 600px), (max-height: 500px)"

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

  startDrag(event) {
    event.preventDefault()
    const container = this.element
    const onMove = (moveEvent) => {
      const rect = container.getBoundingClientRect()
      const offset = moveEvent.clientY - rect.top
      const logFlex = Math.min(Math.max(offset, 40), rect.height - 40)
      const chatFlex = rect.height - logFlex
      container.style.setProperty("--log-flex", logFlex)
      container.style.setProperty("--chat-flex", chatFlex)
    }
    const onUp = () => {
      document.removeEventListener("pointermove", onMove)
      document.removeEventListener("pointerup", onUp)
      localStorage.setItem(CHAT_FLEX_KEY, JSON.stringify({
        log: container.style.getPropertyValue("--log-flex"),
        chat: container.style.getPropertyValue("--chat-flex")
      }))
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
      const { log, chat } = JSON.parse(saved)
      if (log) this.element.style.setProperty("--log-flex", log)
      if (chat) this.element.style.setProperty("--chat-flex", chat)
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
    if (this.panelTarget.classList.contains("minimized") || this._closedOnPhone()) {
      this.unreadCount += newMessages
      this._showBadge()
    }
  }

  // On phones the log and chat sit in a slide-in panel that is closed by default.
  _closedOnPhone() {
    return matchMedia(PHONE).matches && !document.getElementById("game-area")?.classList.contains("log-open")
  }

  // Called by the 💬 toggle (gameboard.js) when the panel opens.
  panelOpened() {
    if (!this.panelTarget.classList.contains("minimized")) this._clearBadge()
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
