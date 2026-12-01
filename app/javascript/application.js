// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { Turbo } from "@hotwired/turbo-rails"
import "controllers"
import "@popperjs/core"
import "bootstrap"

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
