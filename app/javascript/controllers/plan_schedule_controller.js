import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["fixed", "time", "vote"]

  connect() { this.refresh() }

  refresh() {
    const meal = this.element.querySelector('input[name="nomikai[meal_period]"]:checked')?.value || "dinner"
    const mode = this.element.querySelector('input[name="nomikai[time_mode]"]:checked')?.value || "fixed"
    const [first, last, fallback] = meal === "lunch" ? [11, 15, "12:00"] : [17, 22, "19:00"]
    const slots = []
    for (let hour = first; hour <= last; hour++) {
      slots.push(`${String(hour).padStart(2, "0")}:00`)
      if (hour < last) slots.push(`${String(hour).padStart(2, "0")}:30`)
    }
    const current = this.timeTarget.value
    if (Array.from(this.timeTarget.options, option => option.value).join() !== slots.join()) {
      this.timeTarget.replaceChildren(...slots.map(slot => new Option(slot, slot)))
      this.timeTarget.value = slots.includes(current) ? current : fallback
    }
    this.fixedTarget.hidden = mode !== "fixed"
    this.timeTarget.disabled = mode !== "fixed"
    this.timeTarget.required = mode === "fixed"
    this.voteTarget.hidden = mode !== "vote"
  }
}
