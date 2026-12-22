import { Controller } from "@hotwired/stimulus"

const SLOTS = { boards: 4, goals: 3, tasks: 4 }
const NEEDED = { boards: 4, goals: 3 }

// The New Game form. A checked item can turn up at random while its expansion is on (its checkbox is
// disabled when it's off); a picked one is in the game for sure, whatever its expansion.
// `picked` is the truth about picks: sync() writes it to the form at once, draw() shows it, animated,
// as soon as the boards' pictures have arrived.
export default class extends Controller {
  static targets = ["expansion", "item", "slot", "inputs", "problem", "submit"]
  static values = { previewUrl: String, picks: Object }

  connect() {
    this.pictures = new Map()
    this.picked = Object.fromEntries(Object.entries(SLOTS).map(([kind, count]) => [kind, Array(count).fill(null)]))
    this.load(this.picksValue)
    this.update({ animate: false })
  }

  // Picks as the server gives them: see GameSetup.picks.
  load({ boards, goals, tasks, noTasks }) {
    boards.forEach((board, i) => { this.picked.boards[i] = board && { id: String(board[0]), rotated: board[1] === 1 } })
    for (const [kind, ids] of Object.entries({ goals, tasks })) {
      this.picked[kind] = this.picked[kind].map((_, i) => ids[i] ? { id: ids[i] } : null)
    }
    if (noTasks) this.itemsOf("tasks").forEach(item => { item.checked = false })
    this.eachPick((kind, { id }) => { this.item(kind, id).checked = true })
  }

  // --- What the player does ---

  change({ target }) {
    if (!target.matches("[data-expansion], [data-kind]")) return
    this.update()
  }

  preset({ target }) {
    const { picks } = target.selectedOptions[0].dataset
    if (!picks) return
    this.load(JSON.parse(picks))
    this.update()
  }

  checkAll(event) { this.checkEach(event, () => true) }
  checkNone(event) { this.checkEach(event, item => this.isPicked(item)) }

  checkEach({ currentTarget }, checked) {
    currentTarget.closest("section").querySelectorAll("[data-kind]").forEach(item => { item.checked = checked(item) })
    this.update()
  }

  toggle({ currentTarget }) {
    const section = currentTarget.closest("section")
    const open = section.dataset.open !== "true"
    section.dataset.open = open
    currentTarget.setAttribute("aria-expanded", open)
  }

  pick({ currentTarget }) {
    const item = this.itemBeside(currentTarget)
    const { kind } = item.dataset
    item.checked = true
    const open = this.picked[kind].indexOf(null)
    if (open >= 0 && !this.isPicked(item)) this.picked[kind][open] = this.newPick(item)
    this.update()
  }

  remove({ currentTarget }) {
    const { kind, index } = this.slotOf(currentTarget)
    this.release(this.item(kind, this.picked[kind][index].id))
  }

  unpick({ currentTarget }) {
    this.release(currentTarget.closest("li").querySelector("[data-kind]"))
  }

  // Out of the game, still in the pool.
  release(item) {
    const { kind } = item.dataset
    this.picked[kind][this.indexOf(kind, item.value)] = null
    this.update()
    item.nextElementSibling.focus({ preventScroll: true }) // the button is gone
  }

  flip({ currentTarget }) {
    const { index } = this.slotOf(currentTarget)
    const board = this.picked.boards[index]
    this.picked.boards[index] = { ...board, rotated: !board.rotated }
    this.update({ flipped: board.id })
  }

  swap({ currentTarget, params }) {
    const { index } = this.slotOf(currentTarget)
    this.exchange("boards", index, params.with)
    this.update()
    this.slotTargets[params.with].focus({ preventScroll: true })
  }

  dragStart(event) {
    const item = this.itemBeside(event.currentTarget)
    this.dragged = item
    event.dataTransfer.effectAllowed = "copy"
    event.dataTransfer.setData("text/plain", item.dataset.name)
    this.element.dataset.dragging = item.dataset.kind
  }

  dragEnd() {
    this.dragged = null
    delete this.element.dataset.dragging
  }

  dragOver(event) {
    if (this.dragged?.dataset.kind !== event.currentTarget.dataset.kind) return
    event.preventDefault() // allows the drop
    event.currentTarget.classList.add("drop-here")
  }

  dragLeave({ currentTarget, relatedTarget }) {
    if (!currentTarget.contains(relatedTarget)) currentTarget.classList.remove("drop-here")
  }

  drop(event) {
    const item = this.dragged
    const { kind, index } = this.slotOf(event.currentTarget)
    event.currentTarget.classList.remove("drop-here")
    if (item?.dataset.kind !== kind) return
    event.preventDefault()
    item.checked = true
    const from = this.indexOf(kind, item.value)
    if (from >= 0) this.exchange(kind, from, index)
    else this.picked[kind][index] = this.newPick(item)
    this.update()
  }

  // --- Showing it ---

  update(options = {}) {
    this.sync()
    this.draw(options)
  }

  sync() {
    this.inputsTarget.replaceChildren()
    this.addInput("[pool][boards][]", "") // the pool is always sent, even when it is empty

    for (const section of this.expansionTargets) {
      const off = section.querySelector("[data-expansion]")?.checked === false
      const items = [...section.querySelectorAll("[data-kind]")]
      section.classList.toggle("off", off)
      section.querySelectorAll("[data-kind], .ng-all button").forEach(control => { control.disabled = off })
      section.querySelector("[data-count]").textContent = off ? "Off" : `${items.filter(i => i.checked).length} of ${items.length}`
      // Disabled checkboxes aren't sent; these let a refused form come back as it was.
      if (off) items.filter(i => !i.checked).forEach(i => this.addInput(`[unchecked][${i.dataset.kind}][]`, i.value))
    }
    this.eachPick((kind, { id }, i) => { if (!this.item(kind, id).checked) this.picked[kind][i] = null })

    for (const item of this.itemTargets) {
      item.parentElement.classList.toggle("picked", this.isPicked(item))
      item.nextElementSibling.setAttribute("aria-pressed", this.isPicked(item))
    }

    this.eachPick((kind, { id, rotated }, i) => {
      if (kind !== "boards") return this.addInput(`[${kind}][]`, id)
      this.addInput(`[boards][${i}][id]`, id)
      this.addInput(`[boards][${i}][rotated]`, rotated ? "1" : "0")
    })

    const missing = Object.entries(NEEDED)
      .map(([kind, needed]) => [needed - this.itemsOf(kind).filter(item => this.inPool(item) || this.isPicked(item)).length, kind])
      .filter(([short]) => short > 0)
      .map(([short, kind]) => `${short} more ${short === 1 ? kind.slice(0, -1) : kind}`)
    this.problemTarget.textContent = missing.length ? `Pick ${missing.join(" and ")}` : ""
    this.submitTarget.disabled = missing.length > 0
  }

  async draw({ animate = true, flipped } = {}) {
    const latest = this.latest = {}
    await Promise.all(this.picked.boards.filter(Boolean).map(board => this.picture(board)))
    if (this.latest !== latest) return // a later change draws both

    const before = this.boardsShown()
    this.slotTargets.forEach(slot => this.show(slot))
    if (animate && !matchMedia("(prefers-reduced-motion: reduce)").matches) this.animate(before, flipped)
    // Have the other side at hand, so a flip starts at once.
    this.picked.boards.filter(Boolean).forEach(board => this.picture({ ...board, rotated: !board.rotated }))
  }

  // Each board on the map: id => its picture and quadrant.
  boardsShown() {
    return new Map([...this.element.querySelectorAll(".ng-quad [data-board]:not(.leaving)")]
      .map(picture => [picture.dataset.board, { picture, quad: picture.closest(".ng-quad") }]))
  }

  // Not startViewTransition: it freezes the page for a moment, and loses clicks made meanwhile.
  animate(before, flipped) {
    const timing = { duration: 200, easing: "ease-out" }
    const after = this.boardsShown()
    for (const [id, { picture, quad }] of after) {
      const old = before.get(id)
      if (!old) {
        picture.animate({ scale: [0, 1] }, timing)
      } else if (id === flipped) {
        picture.animate({ rotate: ["-180deg", "0deg"] }, { ...timing, duration: 250 })
      } else if (old.quad !== quad) {
        const from = old.quad.getBoundingClientRect(), to = quad.getBoundingClientRect()
        picture.animate({ translate: [`${from.x - to.x}px ${from.y - to.y}px`, "0 0"] }, timing)
      }
    }
    for (const [id, { picture, quad }] of before) {
      if (after.has(id)) continue
      picture.classList.add("leaving")
      quad.querySelector("[data-face]").append(picture)
      picture.animate({ scale: [1, 0] }, timing).finished.finally(() => picture.remove())
    }
  }

  show(slot) {
    const { kind, index } = this.slotOf(slot)
    const pick = this.picked[kind][index]
    const face = slot.querySelector("[data-face]")
    slot.classList.toggle("filled", !!pick)
    if (kind === "boards") this.showBoard(slot, face, pick, index)
    else this.showCard(face, pick, kind, index)
  }

  showBoard(slot, face, board, index) {
    const name = board && this.item("boards", board.id).dataset.name
    slot.setAttribute("aria-label", `${slot.dataset.place}: ${board ? name + (board.rotated ? " (rotated)" : "") : "random"}`)
    if (board) slot.tabIndex = 0
    else slot.removeAttribute("tabindex")
    // What is shown already stays, along with any animation it is in.
    const drawn = board ? `${this.pictureKey(board)}&loaded=${this.pictures.has(this.pictureKey(board))}` : "random"
    if (face.dataset.drawn === drawn) return
    face.dataset.drawn = drawn
    if (!board) return face.replaceChildren(this.build("div", "ng-unknown", "?"))

    const template = document.createElement("template")
    template.innerHTML = this.pictures.get(this.pictureKey(board)) || ""
    let picture = template.content.querySelector(".quadrant")
    if (picture) {
      picture.querySelectorAll("[id]").forEach(hex => hex.removeAttribute("id")) // each is drawn as the first quadrant
      picture.className = `quadrant ${index % 2 ? "right" : "left"} ${index > 1 ? "bottom" : "top"}`
    } else {
      picture = this.build("div", "ng-unknown quadrant-name", name)
    }
    picture.dataset.board = board.id
    face.replaceChildren(picture)
  }

  showCard(face, pick, kind, index) {
    if (!pick) {
      const random = kind === "goals" || this.randomTaskSlots().includes(index)
      face.replaceChildren(...(random ? [this.build("div", "ng-unknown", "?")] : []))
      face.parentElement.classList.toggle("empty", !random)
      return
    }
    const { name, description } = this.item(kind, pick.id).dataset
    face.replaceChildren(this.build("strong", "", name), this.build("small", "", description))
    face.parentElement.classList.remove("empty")
    face.parentElement.querySelector(".ng-remove").setAttribute("aria-label", `Remove ${name}`)
  }

  // Empty task slots sure to be filled at random: one per Crossroads board on the map, while tasks last.
  randomTaskSlots() {
    const crossroads = this.picked.boards.filter(board => board &&
      this.item("boards", board.id).closest("section").dataset.key === "crossroads").length
    const picked = this.picked.tasks.filter(Boolean).length
    const drawable = this.itemsOf("tasks").filter(item => this.inPool(item) && !this.isPicked(item)).length
    const random = Math.max(0, Math.min(crossroads - picked, drawable))
    return this.picked.tasks.flatMap((task, i) => task ? [] : [i]).slice(0, random)
  }

  // --- Helpers ---

  item(kind, id) { return this.itemsOf(kind).find(item => item.value === id) }
  itemsOf(kind) { return this.itemTargets.filter(item => item.dataset.kind === kind) }
  itemBeside(name) { return name.previousElementSibling }
  inPool(item) { return item.checked && !item.disabled }
  isPicked(item) { return this.indexOf(item.dataset.kind, item.value) >= 0 }
  indexOf(kind, id) { return this.picked[kind].findIndex(pick => pick?.id === id) }
  newPick(item) { return { id: item.value, rotated: false } }

  slotOf(element) {
    const { kind, index } = element.closest("[data-setup-target=slot]").dataset
    return { kind, index: Number(index) }
  }

  exchange(kind, a, b) {
    const picks = this.picked[kind]
    ;[picks[a], picks[b]] = [picks[b], picks[a]]
  }

  eachPick(callback) {
    for (const [kind, picks] of Object.entries(this.picked)) picks.forEach((pick, i) => pick && callback(kind, pick, i))
  }

  pictureKey({ id, rotated }) { return `board=${id}&rotated=${rotated ? 1 : 0}` }

  // Fetches a board's picture once. Without it the quadrant shows the board's name, and the next draw retries.
  async picture(board) {
    const key = this.pictureKey(board)
    if (!this.pictures.has(key)) {
      this.pictures.set(key, fetch(`${this.previewUrlValue}?${key}`).then(r => r.ok ? r.text() : null).catch(() => null))
    }
    const html = await this.pictures.get(key)
    if (html) this.pictures.set(key, html)
    else this.pictures.delete(key)
  }

  addInput(name, value) {
    const input = document.createElement("input")
    Object.assign(input, { type: "hidden", name: `game[setup]${name}`, value })
    this.inputsTarget.append(input)
  }

  build(tag, className, text) {
    const element = document.createElement(tag)
    element.className = className
    element.textContent = text
    return element
  }
}
