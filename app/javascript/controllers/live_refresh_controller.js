import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { onStreamReconnect } from "controllers/stream_reconnect"

// Applies the page refreshes the server broadcasts (Nomikai#broadcast_live_update).
// The page morphs in place, but never while someone is mid-action: with a dialog open or
// a form busy it waits, then refreshes once they're done. After a dropped connection it
// refreshes once to catch up on anything it missed.
export default class extends Controller {
  connect() {
    this.beforeStreamRender = this.beforeStreamRender.bind(this)
    this.resume = this.resume.bind(this)
    document.addEventListener("turbo:before-stream-render", this.beforeStreamRender)
    // Dialog "close" events don't bubble, so listen in the capture phase.
    document.addEventListener("close", this.resume, true)
    window.addEventListener("pageshow", this.resume)
    this.reconnects = onStreamReconnect(this.element, () => this.refresh())
  }

  disconnect() {
    document.removeEventListener("turbo:before-stream-render", this.beforeStreamRender)
    document.removeEventListener("close", this.resume, true)
    window.removeEventListener("pageshow", this.resume)
    this.reconnects.disconnect()
    this.pending = false
  }

  beforeStreamRender(event) {
    if (event.target.getAttribute("action") !== "refresh" || !this.busy) return
    event.preventDefault()
    this.pending = true
  }

  resume() {
    if (this.pending) this.refresh()
  }

  refresh() {
    if (this.busy) {
      this.pending = true
      return
    }
    this.pending = false
    Turbo.session.refresh(document.baseURI)
  }

  get busy() {
    return Boolean(document.querySelector('dialog[open], [aria-busy="true"]'))
  }
}
