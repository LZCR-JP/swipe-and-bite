// Calls back when a <turbo-cable-stream-source> inside root reconnects after a dropped
// connection (sleep, network change, deploy), so the page can catch up on broadcasts it
// missed while offline. Turbo toggles the "connected" attribute as the subscription changes.
export function onStreamReconnect(root, callback) {
  const dropped = new WeakSet()
  const observer = new MutationObserver((mutations) => {
    for (const { target } of mutations) {
      if (target.localName !== "turbo-cable-stream-source") continue
      if (!target.hasAttribute("connected")) dropped.add(target)
      else if (dropped.delete(target)) callback()
    }
  })
  observer.observe(root, { subtree: true, attributes: true, attributeFilter: ["connected"] })
  return observer
}
