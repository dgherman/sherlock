import { Controller } from "@hotwired/stimulus"

// The desktop sidebar: drag or arrow-key its edge to resize it, double-click the edge for the default
// width, or collapse it to icons. The sidebar cookie keeps the choice, so pages render at that size.
// The limits match ApplicationHelper::SIDEBAR_*.
const WIDTH = 240, MIN = 200, MAX = 420, COLLAPSED = 64

export default class extends Controller {
  static targets = ["toggle", "handle"]
  static values = { width: Number }

  get collapsed() {
    return this.element.dataset.collapsed === "true"
  }

  toggle() {
    this.show(this.widthValue, !this.collapsed)
    this.save()
  }

  resize(event) {
    event.preventDefault()
    const left = this.element.getBoundingClientRect().left
    const move = (e) => this.show(e.clientX - left, false)
    const stop = () => {
      window.removeEventListener("pointermove", move)
      window.removeEventListener("pointerup", stop)
      document.body.style.removeProperty("user-select")
      this.save()
    }
    document.body.style.userSelect = "none"
    window.addEventListener("pointermove", move)
    window.addEventListener("pointerup", stop)
  }

  nudge(event) {
    const step = { ArrowLeft: -16, ArrowRight: 16 }[event.key]
    if (!step) return

    event.preventDefault()
    this.show(this.widthValue + step, false)
    this.save()
  }

  reset() {
    this.show(WIDTH, false)
    this.save()
  }

  show(width, collapsed) {
    this.widthValue = Math.round(Math.min(MAX, Math.max(MIN, width)))
    this.element.dataset.collapsed = collapsed
    this.element.style.width = `${collapsed ? COLLAPSED : this.widthValue}px`
    this.handleTarget.setAttribute("aria-valuenow", this.widthValue)
    this.toggleTarget.setAttribute("aria-expanded", !collapsed)
    this.toggleTarget.title = collapsed ? "Expand sidebar" : "Collapse sidebar"
  }

  save() {
    const value = this.collapsed ? `${this.widthValue},collapsed` : this.widthValue
    document.cookie = `sidebar=${encodeURIComponent(value)}; path=/; max-age=31536000; samesite=lax`
  }
}
