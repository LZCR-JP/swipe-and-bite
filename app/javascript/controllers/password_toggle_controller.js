import { Controller } from "@hotwired/stimulus"

// Shows or hides a password field's value.
export default class extends Controller {
  static targets = ["input", "button"]

  toggle() {
    const reveal = this.inputTarget.type === "password"
    this.inputTarget.type = reveal ? "text" : "password"
    this.buttonTarget.textContent = reveal ? "Hide" : "Show"
    this.buttonTarget.setAttribute("aria-pressed", String(reveal))
    this.buttonTarget.setAttribute("aria-label", reveal ? "Hide password" : "Show password")
  }
}
