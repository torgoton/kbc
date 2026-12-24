import { Controller } from "@hotwired/stimulus"

const wait = ms => new Promise(resolve => setTimeout(resolve, ms))
const PIECE = ".hex-settlement, .hex-scout, .hex-wall"

// Plays back what happened since my last turn, on the live board. The server sends each move's
// changed hexes and panel parts already drawn; the live ones they stand in for are kept, and put
// back by stop(). Anything that touches the real game (a broadcast, a click on the board) stops
// the replay first.
export default class extends Controller {
  static values = { url: String, animate: Boolean }

  connect() {
    this.live = new Map()
    this.label = this.element.textContent
    this.events = new AbortController()
    const { signal } = this.events
    document.addEventListener("turbo:before-stream-render", (e) => {
      if (/^(board|map-cell-|game_player_)/.test(e.target.getAttribute("target") || "")) this.stop()
    }, { signal })
    document.addEventListener("turbo:before-cache", () => this.stop(), { signal })
    document.getElementById("board")?.addEventListener("click", () => this.stop(), { signal, capture: true })
  }

  disconnect() {
    this.stop()
    this.events.abort()
  }

  async toggle() {
    if (this.run) return this.stop()
    const run = this.run = { animations: new Set(), flyers: new Set() }
    this.element.textContent = "Stop replay"
    this.caption("")
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" } })
      if (!response.ok) throw new Error(response.status)
      const { start, panels, steps } = await response.json()
      if (run !== this.run) return
      document.getElementById("board-viewport")?.dispatchEvent(new CustomEvent("board-fit"))
      start.forEach(html => this.swap(html))
      this.swapPanels(panels)
      await wait(800)
      for (const step of steps) {
        if (run !== this.run) return
        await this.play(step)
        if (run !== this.run) return
        this.swapPanels(step.panels) // once the pieces have landed
        await wait(this.moving && step.hexes.length ? 300 : 1000)
      }
      await wait(500)
      if (run === this.run) this.stop()
    } catch (error) {
      if (run !== this.run) return
      this.stop()
      this.caption("Couldn't load the replay")
      setTimeout(() => { if (!this.run) this.caption("") }, 4000)
      console.error(error)
    }
  }

  stop() {
    const run = this.run
    if (!run) return
    this.run = null
    run.animations.forEach(animation => animation.cancel())
    run.flyers.forEach(flyer => flyer.remove())
    this.live.forEach((el, selector) => document.querySelector(selector)?.replaceWith(el))
    this.live.clear()
    this.unmark()
    this.element.textContent = this.label
    this.caption("")
  }

  get moving() { return this.animateValue && !matchMedia("(prefers-reduced-motion: reduce)").matches }

  // The phone layout (same query as game_board.css): the player panels may be off screen, so
  // pieces drop in from above their hex instead of crossing the page.
  get phone() { return matchMedia("(max-width: 600px), (max-height: 500px)").matches }

  async play({ message, player, from, to, hexes }) {
    const run = this.run
    const panel = document.getElementById(`game_player_${player}`)
    const lifted = from && this.hex(from)?.querySelector(PIECE)
    const lift = lifted && { piece: lifted, box: lifted.getBoundingClientRect() }
    const tiles = new Map(hexes.map(html => this.tileIn(html)).filter(Boolean))

    this.unmark()
    hexes.forEach(html => this.swap(html))
    ;[from, to].forEach(cell => cell && this.hex(cell)?.classList.add("replay-hex"))
    this.caption(message)
    if (!this.moving) return

    const piece = to && this.hex(to)?.querySelector(PIECE)
    if (piece) {
      const start = lift?.box || (!this.phone && piece.matches(".hex-settlement") &&
        panel?.querySelector(".settlement-icon")?.getBoundingClientRect())
      if (start) await this.fly(piece, start, piece.getBoundingClientRect(), { hide: piece })
      else await this.drop(piece)
      if (run !== this.run) return
      piece.style.transformOrigin = "50% 100%"
      await this.animate(piece, [{ transform: "scale(1.18, 0.8)" }, { transform: "scale(0.95, 1.08)" }, { transform: "none" }], 190)
    } else if (lift) {
      const { left, top, width, height } = lift.box
      await this.fly(lift.piece, lift.box, { left, top: top - height, width, height }, { fade: true })
    }

    const purse = panel?.querySelector(".player-tiles")?.getBoundingClientRect()
    for (const [id, tile] of tiles) {
      if (run !== this.run) return
      const box = document.getElementById(id)?.getBoundingClientRect()
      if (!box) continue
      const end = this.phone || !purse
        ? { left: box.left, top: box.top - box.height, width: box.width, height: box.height }
        : { left: purse.left, top: purse.top, width: box.width, height: box.height }
      await this.fly(tile, box, end, { fade: true })
    }
  }

  hex(cell) { return document.getElementById(`map-cell-${cell}`) }

  parse(html) {
    const template = document.createElement("template")
    template.innerHTML = html.trim()
    return template.content.firstElementChild
  }

  swap(html) {
    const hex = this.parse(html)
    this.standIn(`#${hex.id}`, hex)
  }

  // Inert: a tile as it was then must not be playable now.
  swapPanels(panels) {
    for (const [selector, html] of Object.entries(panels)) {
      const part = this.parse(html)
      part.inert = true
      this.standIn(selector, part)
    }
  }

  standIn(selector, el) {
    const shown = document.querySelector(selector)
    if (!shown) return
    if (!this.live.has(selector)) this.live.set(selector, shown)
    shown.replaceWith(el)
  }

  // [hex id, tile] when this change takes a tile off the hex: its count drops, or it was the last.
  tileIn(html) {
    const next = this.parse(html)
    const tile = document.getElementById(next.id)?.querySelector(".tile-container")
    const count = el => Number(el?.querySelector(".tile-counter")?.textContent || (el ? 1 : 0))
    if (tile && count(next.querySelector(".tile-container")) < count(tile)) return [next.id, tile]
  }

  // Flies a copy of `el` above the page from one box to another, over anything that would clip it.
  async fly(el, from, to, { hide, fade } = {}) {
    const run = this.run
    const flyer = el.cloneNode(true)
    flyer.querySelector(".tile-counter")?.remove()
    Object.assign(flyer.style, {
      position: "fixed", left: 0, top: 0, right: "auto", bottom: "auto", margin: 0, zIndex: 60,
      width: `${to.width}px`, height: `${to.height}px`, transformOrigin: "0 0", pointerEvents: "none"
    })
    document.body.append(flyer)
    run.flyers.add(flyer)
    if (hide) hide.style.visibility = "hidden"
    const at = (x, y, scale) => `translate(${x}px, ${y}px) scale(${scale})`
    await this.animate(flyer, [
      { transform: at(from.left, from.top, from.width / to.width), opacity: 1 },
      { transform: at((from.left + to.left) / 2, (from.top + to.top) / 2 - to.height, 1.25), opacity: 1 },
      { transform: at(to.left, to.top, 1), opacity: fade ? 0 : 1 }
    ], 560, "cubic-bezier(0.4, 0, 0.3, 1)")
    flyer.remove()
    run.flyers.delete(flyer)
    if (hide) hide.style.visibility = ""
  }

  drop(piece) {
    return this.animate(piece, [{ transform: "translateY(-160%) scale(1.3)", opacity: 0 }, { transform: "none", opacity: 1 }], 300, "ease-in")
  }

  async animate(el, frames, duration, easing = "ease-out") {
    const { animations } = this.run
    const animation = el.animate(frames, { duration, easing })
    animations.add(animation)
    await animation.finished.catch(() => {}) // canceled by stop()
    animations.delete(animation)
  }

  unmark() { document.querySelectorAll(".replay-hex").forEach(hex => hex.classList.remove("replay-hex")) }

  caption(text) {
    const output = document.getElementById("replay-caption")
    const bar = document.getElementById("turn-state")
    if (!output || !bar) return
    const { left, top, width, height } = bar.getBoundingClientRect()
    Object.assign(output.style, { left: `${left}px`, top: `${top}px`, width: `${width}px`, height: `${height}px`, fontSize: getComputedStyle(bar).fontSize })
    output.textContent = text
  }
}
