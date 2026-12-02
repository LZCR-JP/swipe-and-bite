import { Controller } from "@hotwired/stimulus"

const LENGTH = 4
const MEAL_EMOJI = { breakfast: "🥐", lunch: "🍱", dinner: "🍝" }
const AUTO_SUBMIT_DELAY = 1600 // long enough to read the preview card

// Four single-digit boxes for the join code. Mirrors the code into a hidden `code` field
// (what JoinCodesController#create reads), previews the plan once all 4 digits are in,
// and submits on its own shortly after a match.
export default class extends Controller {
  static targets = ["digit", "hidden", "group", "status", "preview", "previewEmoji",
                    "previewTitle", "previewMeta", "submit", "label", "arrow"]
  static values = { previewUrl: String }

  connect() {
    this.serverError = this.statusTarget.textContent.trim() !== ""
    this.sync({ check: !this.serverError })
  }

  disconnect() {
    this.cancelPending()
  }

  // ---------- Events ----------

  input(event) {
    const box = event.target
    const index = this.digitTargets.indexOf(box)
    const digits = box.value.replace(/\D/g, "")

    if (digits.length > 1) {
      // Autofill (one-time-code) or a fast mobile keyboard can drop several digits in one box.
      this.fill(digits, index)
    } else {
      box.value = digits
      if (digits && index < LENGTH - 1) this.digitTargets[index + 1].focus()
    }
    this.sync()
  }

  keydown(event) {
    const index = this.digitTargets.indexOf(event.target)

    if (event.key === "Backspace" && event.target.value === "" && index > 0) {
      event.preventDefault()
      const previous = this.digitTargets[index - 1]
      previous.value = ""
      previous.focus()
      this.sync()
    } else if (event.key === "ArrowLeft" && index > 0) {
      event.preventDefault()
      this.digitTargets[index - 1].focus()
    } else if (event.key === "ArrowRight" && index < LENGTH - 1) {
      event.preventDefault()
      this.digitTargets[index + 1].focus()
    } else if (event.key.length === 1 && !/\d/.test(event.key) && !event.metaKey && !event.ctrlKey) {
      event.preventDefault() // ignore anything that isn't a digit
    }
  }

  paste(event) {
    event.preventDefault()
    const digits = (event.clipboardData || window.clipboardData).getData("text").replace(/\D/g, "")
    if (!digits) return

    const start = digits.length >= LENGTH ? 0 : this.digitTargets.indexOf(event.target)
    this.fill(digits, start)
    this.sync()
  }

  focus(event) {
    event.target.select()
  }

  // ---------- State ----------

  fill(digits, start) {
    const chars = digits.slice(0, LENGTH - start).split("")
    chars.forEach((char, offset) => { this.digitTargets[start + offset].value = char })
    const next = Math.min(start + chars.length, LENGTH - 1)
    this.digitTargets[next].focus()
  }

  get code() {
    return this.digitTargets.map((box) => box.value).join("")
  }

  sync({ check = true } = {}) {
    const code = this.code
    this.hiddenTarget.value = code
    this.cancelPending()
    this.resetFeedback({ keepServerError: !check })

    if (code.length === LENGTH && /^\d+$/.test(code)) {
      this.setSubmit({ enabled: true, label: "Continue" })
      if (check) this.lookup(code)
    } else {
      this.setSubmit({ enabled: false, label: "Continue" })
    }
  }

  async lookup(code) {
    this.request = new AbortController()
    const url = new URL(this.previewUrlValue, window.location.origin)
    url.searchParams.set("code", code)

    let response
    try {
      response = await fetch(url, { headers: { Accept: "application/json" }, signal: this.request.signal })
    } catch (error) {
      if (error.name !== "AbortError") this.setSubmit({ enabled: true, label: "Continue" }) // offline: let the server decide
      return
    }
    if (code !== this.code) return // the user kept typing

    const data = await response.json().catch(() => ({}))
    if (response.ok) {
      this.found(data)
    } else if (response.status === 404) {
      this.notFound()
    } else {
      this.showStatus(data.message || "Something went wrong. Please try again.", "is-error")
      this.setSubmit({ enabled: response.status !== 410, label: "Continue" })
    }
  }

  found(plan) {
    this.groupTarget.classList.add("is-found")
    this.showStatus("● Plan found", "is-found")

    const meal = plan.meal ? plan.meal.charAt(0).toUpperCase() + plan.meal.slice(1) : "Meal"
    this.previewEmojiTarget.textContent = MEAL_EMOJI[plan.meal] || "🍽️"
    this.previewTitleTarget.textContent = [`${meal} plan`, plan.location].filter(Boolean).join(" · ")
    this.previewMetaTarget.textContent = [
      plan.when_label,
      plan.host_name && `hosted by ${plan.host_name}`,
      plan.people && `${plan.people} ${plan.people === 1 ? "person" : "people"}`
    ].filter(Boolean).join(" · ")
    this.previewTarget.classList.add("is-visible")

    this.setSubmit({ enabled: true, label: "Join this plan", arrow: true })
    this.autoSubmit = setTimeout(() => this.element.requestSubmit(this.submitTarget), AUTO_SUBMIT_DELAY)
  }

  notFound() {
    this.groupTarget.classList.add("is-error")
    this.showStatus("Code not found — check with your host", "is-error")
    this.setSubmit({ enabled: false, label: "Continue" })

    this.clearTimer = setTimeout(() => {
      this.groupTarget.classList.remove("is-error")
      this.digitTargets.forEach((box) => { box.value = "" })
      this.hiddenTarget.value = ""
      this.digitTargets[0].focus()
    }, 650)
  }

  resetFeedback({ keepServerError = false } = {}) {
    this.groupTarget.classList.remove("is-found", "is-error")
    this.previewTarget.classList.remove("is-visible")
    if (!keepServerError) this.showStatus("", null)
  }

  showStatus(text, state) {
    this.statusTarget.textContent = text
    this.statusTarget.classList.remove("is-found", "is-error")
    if (state) this.statusTarget.classList.add(state)
  }

  setSubmit({ enabled, label, arrow = false }) {
    this.submitTarget.disabled = !enabled
    this.labelTarget.textContent = label
    this.arrowTarget.hidden = !arrow
  }

  cancelPending() {
    this.request?.abort()
    clearTimeout(this.autoSubmit)
    clearTimeout(this.clearTimer)
  }
}
