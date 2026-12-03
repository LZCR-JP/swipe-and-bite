import { Controller } from "@hotwired/stimulus"

// Scrolls this element into view once, e.g. after the host finishes swiping.
export default class extends Controller {
  connect() {
    const smooth = !window.matchMedia("(prefers-reduced-motion: reduce)").matches
    requestAnimationFrame(() => {
      this.element.scrollIntoView({ behavior: smooth ? "smooth" : "auto", block: "start" })
    })
  }
}
