// How pieces and tiles move on the board (the Tabletop look), for the replay and for live moves.

export const PIECE = ".hex-settlement, .hex-scout, .hex-wall"

export const reducedMotion = () => matchMedia("(prefers-reduced-motion: reduce)").matches

// The phone layout (same query as game_board.css): the player panels may be off screen, so
// pieces drop in from above their hex instead of crossing the page.
export const phone = () => matchMedia("(max-width: 600px), (max-height: 500px)").matches

export const tileCount = el => Number(el?.querySelector(".tile-counter")?.textContent || (el ? 1 : 0))

const above = ({ left, top, width, height }) => ({ left, top: top - height, width, height })

// One run of movement: stop() ends all of it at once, leaving every piece in place and showing.
export class Motion {
  animations = new Set()
  flyers = new Set()
  hidden = new Set()

  stop() {
    this.stopped = true
    this.animations.forEach(animation => animation.cancel())
    this.flyers.forEach(flyer => flyer.remove())
    this.hidden.forEach(el => this.show(el))
  }

  hide(el) {
    this.hidden.add(el)
    el.style.visibility = "hidden"
  }

  show(el) {
    this.hidden.delete(el)
    el.style.visibility = ""
  }

  // Brings a piece to its hex: from `start` (a box on the page), or dropped in from above.
  async land(piece, start) {
    if (start) {
      this.hide(piece)
      await this.fly(piece, start, piece.getBoundingClientRect())
      this.show(piece)
    } else {
      this.show(piece)
      await this.animate(piece, [{ transform: "translateY(-160%) scale(1.3)", opacity: 0 }, { transform: "none", opacity: 1 }], 300, "ease-in")
    }
    piece.style.transformOrigin = "50% 100%"
    await this.animate(piece, [{ transform: "scale(1.18, 0.8)" }, { transform: "scale(0.95, 1.08)" }, { transform: "none" }], 190)
  }

  // Takes a piece or tile that was at `box` away: to the corner of `purse`, or up off its hex.
  leave(el, box, purse) {
    const end = purse ? { left: purse.left, top: purse.top, width: box.width, height: box.height } : above(box)
    return this.fly(el, box, end, true)
  }

  // Flies a copy of `el` above the page from one box to another, over anything that would clip it.
  async fly(el, from, to, fade = false) {
    if (this.stopped) return
    const flyer = el.cloneNode(true)
    flyer.querySelector(".tile-counter")?.remove()
    Object.assign(flyer.style, {
      position: "fixed", left: 0, top: 0, right: "auto", bottom: "auto", margin: 0, zIndex: 60, visibility: "visible",
      width: `${to.width}px`, height: `${to.height}px`, transformOrigin: "0 0", pointerEvents: "none"
    })
    document.body.append(flyer)
    this.flyers.add(flyer)
    const at = (x, y, scale) => `translate(${x}px, ${y}px) scale(${scale})`
    await this.animate(flyer, [
      { transform: at(from.left, from.top, from.width / to.width), opacity: 1 },
      { transform: at((from.left + to.left) / 2, (from.top + to.top) / 2 - to.height, 1.25), opacity: 1 },
      { transform: at(to.left, to.top, 1), opacity: fade ? 0 : 1 }
    ], 560, "cubic-bezier(0.4, 0, 0.3, 1)")
    flyer.remove()
    this.flyers.delete(flyer)
  }

  async animate(el, frames, duration, easing = "ease-out") {
    if (this.stopped) return
    const animation = el.animate(frames, { duration, easing })
    this.animations.add(animation)
    await animation.finished.catch(() => {}) // canceled by stop()
    this.animations.delete(animation)
  }
}
