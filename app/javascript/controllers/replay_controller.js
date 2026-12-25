import { Controller } from "@hotwired/stimulus"
import { Motion, PIECE, phone, reducedMotion, tileCount } from "motion"

const wait = ms => new Promise(resolve => setTimeout(resolve, ms))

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
    const run = this.run = new Motion()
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
    run.stop()
    this.live.forEach((el, selector) => document.querySelector(selector)?.replaceWith(el))
    this.live.clear()
    this.unmark()
    this.element.textContent = this.label
    this.caption("")
  }

  get moving() { return this.animateValue && !reducedMotion() }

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
      const supply = !phone() && piece.matches(".hex-settlement") && panel?.querySelector(".settlement-icon")
      await run.land(piece, lift?.box || (supply && supply.getBoundingClientRect()))
    } else if (lift) {
      await run.leave(lift.piece, lift.box)
    }

    const purse = !phone() && panel?.querySelector(".player-tiles")?.getBoundingClientRect()
    for (const [id, tile] of tiles) {
      const box = document.getElementById(id)?.getBoundingClientRect()
      if (box) await run.leave(tile, box, purse)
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
    if (tile && tileCount(next.querySelector(".tile-container")) < tileCount(tile)) return [next.id, tile]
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
