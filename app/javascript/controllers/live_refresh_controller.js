import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { onStreamReconnect } from "controllers/stream_reconnect"

const POLL_MS = 15000

// Keeps a live page current. Primary path: page refreshes the server broadcasts over
// Action Cable (Nomikai#broadcast_live_update). Safety net: every 15 s it compares the
// page's signature with the server's (Nomikai#live_signature) and refreshes on a change.
// Either way the page morphs in place, but never while someone is mid-action: with a
// dialog open or a form busy it waits, then refreshes once they're done. After a dropped
// connection it refreshes once to catch up on anything it missed.
export default class extends Controller {
  static values = { url: String, signature: String }

  connect() {
    this.beforeStreamRender = this.beforeStreamRender.bind(this)
    this.resume = this.resume.bind(this)
    document.addEventListener("turbo:before-stream-render", this.beforeStreamRender)
    // Dialog "close" events don't bubble, so listen in the capture phase.
    document.addEventListener("close", this.resume, true)
    window.addEventListener("pageshow", this.resume)
    this.reconnects = onStreamReconnect(this.element, () => this.refresh())
    if (this.hasUrlValue) this.timer = setInterval(() => this.poll(), POLL_MS)
  }

  disconnect() {
    document.removeEventListener("turbo:before-stream-render", this.beforeStreamRender)
    document.removeEventListener("close", this.resume, true)
    window.removeEventListener("pageshow", this.resume)
    this.reconnects.disconnect()
    clearInterval(this.timer)
    this.request?.abort()
    this.request = null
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

  async poll() {
    if (document.hidden || this.request || this.busy) return
    const request = new AbortController()
    this.request = request
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" }, cache: "no-store", signal: request.signal })
      if (!response.ok || !this.element.isConnected) return
      const { signature } = await response.json()
      // A refresh morphs in the new signature value, so the next poll sees no change.
      if (this.element.isConnected && signature !== this.signatureValue) this.refresh()
    } catch (_) {
      // Temporary network error: the next poll retries.
    } finally {
      if (this.request === request) this.request = null
    }
  }

  get busy() {
    return Boolean(document.querySelector('dialog[open], [aria-busy="true"]'))
  }
}
