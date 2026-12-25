import { Controller } from "@hotwired/stimulus"
import { Motion, PIECE, phone, reducedMotion, tileCount } from "motion"

// Animates moves as they arrive. A broadcast redraws the hexes that changed; what each one showed
// before is compared with what it shows after, so the server says nothing about the move, and an
// undo plays backwards by itself. The board is up to date throughout: only its look lags.
export default class extends Controller {
  connect() {
    this.reset()
    this.events = new AbortController()
    const { signal } = this.events
    document.addEventListener("turbo:before-stream-render", (e) => this.watch(e), { signal })
    document.addEventListener("turbo:before-cache", () => this.stop(), { signal })
  }

  disconnect() {
    this.stop()
    this.events.abort()
  }

  reset() {
    this.motion = new Motion()
    this.changes = { gained: [], lost: [], taken: [] }
  }

  stop() {
    clearTimeout(this.timer)
    this.timer = null
    this.motion.stop()
    this.reset()
  }

  watch(event) {
    const target = event.target.getAttribute("target") || ""
    if (!/^(board$|map-cell-)/.test(target)) return
    const render = event.detail.render
    event.detail.render = async (stream) => {
      if (document.hidden || reducedMotion()) return render(stream)
      const before = this.look(target)
      await render(stream)
      this.compare(before, this.look(target))
    }
  }

  // The pieces and tiles on a hex, or on the whole board, by hex id.
  look(target) {
    const root = document.getElementById(target)
    const hexes = target === "board" ? root?.querySelectorAll(".hex") : root && [root]
    return new Map([...hexes || []].map(hex => {
      const piece = hex.querySelector(PIECE)
      const tile = hex.querySelector(".tile-container")
      const el = piece || tile
      // A piece's drawing is its kind and color, whatever popup or class it has around it.
      return [hex.id, { piece, tile, kind: piece && (piece.innerHTML || "wall"), box: el?.getBoundingClientRect() }]
    }))
  }

  compare(before, after) {
    const { gained, lost, taken } = this.changes
    after.forEach((now, id) => {
      const was = before.get(id)
      if (!was) return
      if (was.kind !== now.kind) {
        if (was.piece) lost.push(was)
        if (now.piece) {
          gained.push(now)
          this.motion.hide(now.piece)
        }
      }
      if (was.tile && !now.piece && tileCount(now.tile) < tileCount(was.tile)) taken.push(was)
    })
    // The hexes of one move render one by one in the same frame: play them together.
    if (gained.length || lost.length || taken.length) this.timer ||= setTimeout(() => this.play())
  }

  async play() {
    this.timer = null
    const { motion, changes: { gained, lost, taken } } = this
    this.changes = { gained: [], lost: [], taken: [] }
    const slid = gained.length === 1 && lost.length === 1 && gained[0].kind === lost[0].kind
    const purse = !phone() && document.querySelector(".player-area:has(.player-spinner) .player-tiles")?.getBoundingClientRect()

    await Promise.all([
      ...gained.map(({ piece, kind, box }) =>
        motion.land(piece, this.inView(box) && (slid ? lost[0].box : this.supply(kind)))),
      ...(slid ? [] : lost).filter(({ box }) => this.inView(box)).map(({ piece, box }) => motion.leave(piece, box))
    ])
    taken.filter(({ box }) => this.inView(box)).forEach(({ tile, box }) => motion.leave(tile, box, purse))
  }

  // Where the piece is drawn in its owner's panel.
  supply(kind) {
    if (phone()) return
    return [...document.querySelectorAll(".supply-display svg")].find(svg => svg.innerHTML === kind)?.getBoundingClientRect()
  }

  // Flights aren't clipped by the map, so one to a hex panned out of it would land on something else.
  inView({ left, top, width, height }) {
    const map = this.element.getBoundingClientRect()
    const x = left + width / 2, y = top + height / 2
    return x > map.left && x < map.right && y > map.top && y < map.bottom
  }
}
