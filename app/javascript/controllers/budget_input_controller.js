import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["range", "amount"]

  connect() { this.update() }

  update() {
    const range = this.rangeTarget
    const value = Number(range.value)
    const min = Number(range.min)
    const max = Number(range.max)
    const ratio = max > min ? Math.max(0, Math.min(1, (value - min) / (max - min))) : 0
    // Align the fill with the thumb center, including at the ends of the track.
    range.style.setProperty("--budget-progress", `${ratio * 100}%`)
    range.style.setProperty("--budget-offset", `${10 - ratio * 20}px`)
    const amount = `¥${value.toLocaleString("en-US")}`
    this.amountTarget.value = amount
    this.rangeTarget.setAttribute("aria-valuetext", amount)
  }
}
