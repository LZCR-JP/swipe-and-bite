// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { Turbo } from "@hotwired/turbo-rails"
import "controllers"
import "@popperjs/core"
import "bootstrap"

// Use an in-page dialog for every Turbo confirmation, including in PWA WebViews.
// Turbo submits the original form only when this promise resolves to true.
let pendingConfirmation = null

Turbo.config.forms.confirm = (message, form, submitter) => {
  if (pendingConfirmation || !form?.isConnected) return Promise.resolve(false)

  return new Promise((resolve) => {
    const dialog = document.createElement("dialog")
    dialog.className = "sb-confirm-dialog"
    dialog.setAttribute("aria-labelledby", "sb-confirm-title")
    dialog.setAttribute("aria-describedby", "sb-confirm-message")
    dialog.setAttribute("data-turbo-temporary", "")
    dialog.innerHTML = `
      <div class="sb-confirm-dialog__content">
        <div class="sb-confirm-dialog__icon" aria-hidden="true"><i class="fa-solid fa-circle-question"></i></div>
        <h2 id="sb-confirm-title">Confirm action</h2>
        <p id="sb-confirm-message"></p>
        <div class="sb-confirm-dialog__actions">
          <button type="button" class="sb-confirm-dialog__accept">Confirm</button>
          <button type="button" class="sb-confirm-dialog__dismiss" autofocus>Go back</button>
        </div>
      </div>`

    const accept = dialog.querySelector(".sb-confirm-dialog__accept")
    const dismiss = dialog.querySelector(".sb-confirm-dialog__dismiss")
    const title = dialog.querySelector("#sb-confirm-title")
    dialog.querySelector("#sb-confirm-message").textContent = message

    // Only presentation varies by action; the original form and request stay intact.
    const action = String(message)
    if (/^Cancel this (plan|gathering)/i.test(action)) {
      title.textContent = "Cancel this plan?"
      accept.textContent = "Cancel plan"
      dismiss.textContent = "Keep plan"
    } else if (/^Delete this plan/i.test(action)) {
      title.textContent = "Delete this plan?"
      accept.textContent = "Delete plan"
      dismiss.textContent = "Keep plan"
    } else if (/^Delete your account/i.test(action)) {
      title.textContent = "Delete your account?"
      accept.textContent = "Delete account"
      dismiss.textContent = "Keep account"
    } else if (/^Stop waiting/i.test(action)) {
      title.textContent = "Stop waiting for votes?"
      accept.textContent = "Stop waiting"
      dismiss.textContent = "Keep waiting"
    } else if (/^Confirm this restaurant/i.test(action)) {
      title.textContent = "Confirm your choice?"
      accept.textContent = "Confirm"
      dismiss.textContent = "Not yet"
    }

    const previousFocus = submitter || document.activeElement
    let finished = false
    const finish = (confirmed) => {
      if (finished) return
      finished = true
      pendingConfirmation = null
      if (dialog.open) dialog.close()
      dialog.remove()
      if (!confirmed && previousFocus?.isConnected) previousFocus.focus({ preventScroll: true })
      resolve(confirmed && form.isConnected && (!submitter || submitter.isConnected))
    }
    pendingConfirmation = finish
    accept.addEventListener("click", () => finish(true))
    dismiss.addEventListener("click", () => finish(false))
    dialog.addEventListener("cancel", (event) => {
      event.preventDefault()
      finish(false)
    })
    dialog.addEventListener("close", () => finish(false))
    dialog.addEventListener("click", (event) => {
      if (event.target === dialog) finish(false)
    })

    document.body.append(dialog)
    try {
      dialog.showModal()
      dismiss.focus({ preventScroll: true })
    } catch (error) {
      // Never fall back to an unsupported browser popup or auto-approve.
      console.error("Unable to open confirmation dialog", error)
      finish(false)
    }
  })
}

// Do not leave a pending destructive action behind on navigation or cached pages.
document.addEventListener("turbo:before-cache", () => pendingConfirmation?.(false))
document.addEventListener("turbo:before-render", () => pendingConfirmation?.(false))
window.addEventListener("pagehide", () => pendingConfirmation?.(false))

// Broadcast on [plan, :notifications] by Nomikai#broadcast_live_update.
// The plan-notifications controller listens for it and fetches the details.
Turbo.StreamActions.plan_update = function () {
  document.dispatchEvent(new CustomEvent("plan:update"))
}

// Live refreshes morph the page from fresh server HTML. Keep what the viewer opened
// (expanded <details>) and each stream source's connection state.
document.addEventListener("turbo:before-morph-attribute", (event) => {
  const { attributeName, mutationType } = event.detail
  const tag = event.target.localName
  if (attributeName === "connected" && tag === "turbo-cable-stream-source") event.preventDefault()
  if (attributeName === "open" && mutationType === "remove" && tag === "details") event.preventDefault()
})

// A morph must not touch an open dialog: removing its `open` attribute hides a modal without
// closing it, leaving the page inert (and wipes content its controller filled in).
document.addEventListener("turbo:before-morph-element", (event) => {
  if (event.target.localName === "dialog" && event.target.open) event.preventDefault()
})
