import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  connect() {
    this.reset = this.reset.bind(this)
    document.addEventListener("turbo:before-render", this.reset)
    window.addEventListener("pagehide", this.reset)
  }

  async start(event) {
    if (event.defaultPrevented) return
    // Only these search forms opt in. No document navigation while the POST runs.
    event.preventDefault()
    if (this.request || this.overlay || document.querySelector(".match-loading")) return

    const form = this.element
    const request = new AbortController()
    this.request = request
    this.error?.remove()
    this.error = null
    form.setAttribute("aria-busy", "true")
    const overlay = document.createElement("div")
    overlay.className = "match-loading"
    overlay.setAttribute("role", "status")
    overlay.setAttribute("aria-live", "polite")
    overlay.innerHTML = '<div class="match-loading__panel"><svg class="match-loading__art" viewBox="0 0 200 150" aria-hidden="true"><ellipse class="match-loading__shadow" cx="100" cy="134" rx="50" ry="5"/><circle class="match-loading__tint" cx="100" cy="72" r="34"/><circle class="match-loading__draw" pathLength="1" cx="100" cy="72" r="50"/><circle class="match-loading__draw match-loading__plate-inner" pathLength="1" cx="100" cy="72" r="34"/><g class="match-loading__steam"><path d="M92 80c-5-6 5-10 0-18"/><path d="M108 80c-5-6 5-10 0-18"/></g><g class="match-loading__fork"><path class="match-loading__draw match-loading__fork-line" pathLength="1" d="M24 36V58M30 36V62M36 36V58M24 58Q24 70 30 70T36 58M30 70V118"/></g><g class="match-loading__spoon"><path class="match-loading__draw match-loading__spoon-line" pathLength="1" d="M170 36a8 13 0 1 0 .01 0ZM170 62V118"/></g></svg><h2>Finding your matches.</h2><p>Looking for spots that fit your group…</p></div>'
    document.body.append(overlay)
    this.overlay = overlay
    overlay.setAttribute("data-turbo-temporary", "")

    try {
      const url = new URL(form.action, window.location.href)
      if (url.origin !== window.location.origin || form.method.toLowerCase() !== "post") {
        throw new Error("Unexpected restaurant search form")
      }
      const data = new FormData(form)
      if (event.submitter?.name) data.append(event.submitter.name, event.submitter.value)
      // Rails button_to already includes its authenticity token and continuation.
      const headers = { Accept: "text/html" }
      const csrf = document.querySelector('meta[name="csrf-token"]')?.content
      if (csrf) headers["X-CSRF-Token"] = csrf
      this.submitter = event.submitter
      if (this.submitter) this.submitter.disabled = true

      const response = await fetch(url, {
        method: "POST",
        body: new URLSearchParams(data),
        headers,
        credentials: "same-origin",
        mode: "same-origin",
        cache: "no-store",
        signal: request.signal
      })
      if (this.request !== request || !form.isConnected) return
      if (new URL(response.url).origin !== window.location.origin ||
          !response.headers.get("Content-Type")?.includes("text/html")) {
        throw new Error("Unexpected restaurant search response")
      }
      const responseHTML = await response.text()
      if (this.request !== request || !form.isConnected) return

      // A handled 503 has a normal app page with its own Try again button.
      // Render that page normally, not Turbo's generic error document renderer.
      const handledUnavailable = response.status === 503 &&
        new DOMParser().parseFromString(responseHTML, "text/html").querySelector(".recommendations-screen .recommendations-empty[role=alert]")
      if (!response.ok && !handledUnavailable) throw new Error(`Search returned ${response.status}`)

      // This POST returns HTML directly (not a GET-able result). Pass the already
      // fetched response to Turbo 8's visit renderer, just as its navigator does.
      // No second POST or GET, and Stimulus/confirmation handlers stay active.
      Turbo.cache.clear()
      Turbo.visit(response.url, {
        action: "advance",
        shouldCacheSnapshot: false,
        response: { statusCode: handledUnavailable ? 200 : response.status, responseHTML, redirected: response.redirected }
      })
    } catch (error) {
      if (this.request !== request || request.signal.aborted || !form.isConnected) return
      this.reset()
      console.error("Restaurant search failed", error)
      const message = document.createElement("p")
      message.className = "flash-toast flash-toast--alert"
      message.setAttribute("role", "alert")
      message.setAttribute("data-turbo-temporary", "")
      message.textContent = "Restaurant search could not finish. Please try again."
      const stack = document.createElement("div")
      stack.className = "flash-stack"
      stack.setAttribute("data-turbo-temporary", "")
      stack.append(message)
      document.body.append(stack)
      this.error = stack
    }
  }

  reset() {
    this.request?.abort()
    this.request = null
    if (this.submitter) this.submitter.disabled = false
    this.submitter = null
    this.overlay?.remove()
    this.overlay = null
    this.element.removeAttribute("aria-busy")
  }

  disconnect() {
    document.removeEventListener("turbo:before-render", this.reset)
    window.removeEventListener("pagehide", this.reset)
    this.reset()
    this.error?.remove()
    this.error = null
  }
}
