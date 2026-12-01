import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  start(event) {
    if (event.defaultPrevented) return
    if (this.overlay) { event.preventDefault(); return }
    this.element.setAttribute("aria-busy", "true")
    const overlay = document.createElement("div")
    overlay.className = "match-loading"
    overlay.setAttribute("role", "status")
    overlay.setAttribute("aria-live", "polite")
    overlay.innerHTML = '<div class="match-loading__panel"><svg class="match-loading__art" viewBox="0 0 200 150" aria-hidden="true"><ellipse class="match-loading__shadow" cx="100" cy="134" rx="50" ry="5"/><circle class="match-loading__tint" cx="100" cy="72" r="34"/><circle class="match-loading__draw" pathLength="1" cx="100" cy="72" r="50"/><circle class="match-loading__draw match-loading__plate-inner" pathLength="1" cx="100" cy="72" r="34"/><g class="match-loading__steam"><path d="M92 80c-5-6 5-10 0-18"/><path d="M108 80c-5-6 5-10 0-18"/></g><g class="match-loading__fork"><path class="match-loading__draw match-loading__fork-line" pathLength="1" d="M24 36V58M30 36V62M36 36V58M24 58Q24 70 30 70T36 58M30 70V118"/></g><g class="match-loading__spoon"><path class="match-loading__draw match-loading__spoon-line" pathLength="1" d="M170 36a8 13 0 1 0 .01 0ZM170 62V118"/></g></svg><h2>Finding your matches.</h2><p>Looking for spots that fit your group…</p></div>'
    document.body.append(overlay)
    this.overlay = overlay
  }

  reset() {
    this.overlay?.remove()
    this.overlay = null
    this.element.removeAttribute("aria-busy")
  }

  disconnect() { this.reset() }
}
