import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "card",
    "image",
    "preview",
    "status",
    "likeButton",
    "dislikeButton",
    "likeStamp",
    "dislikeStamp"
  ]

  static values = {
    threshold: { type: Number, default: 110 }
  }

  // Cached images may load before Stimulus connects; uncached images use the load action.
  imageTargetConnected(image) {
    this.updateImageFit(image)
  }

  fitImage(event) {
    this.updateImageFit(event.currentTarget)
  }

  updateImageFit(image) {
    // Square images use the same centered square frame as landscape images.
    image.classList.toggle("is-landscape", image.naturalWidth >= image.naturalHeight && image.naturalHeight > 0)
  }

  start(event) {
    if (this.submitting || this.dragging) return
    if (event.target.closest("button, a, form")) return
    if (event.button !== undefined && event.button !== 0) return

    this.dragging = true
    this.startX = event.clientX
    this.pointerId = event.pointerId
    this.cardTarget.setPointerCapture(event.pointerId)
    this.cardTarget.style.transition = "none"
    this.cardTarget.classList.add("is-dragging")
  }

  move(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return

    this.dragDistance = event.clientX - this.startX
    if (this.dragFrame != null) return

    // At most one visual update per display frame, even on fast touch screens.
    this.dragFrame = window.requestAnimationFrame(() => {
      this.dragFrame = null
      if (!this.dragging || !this.hasCardTarget) return
      const distance = this.dragDistance
      const rotation = distance / 18
      const strength = Math.min(Math.abs(distance) / this.thresholdValue, 1)

      this.cardTarget.style.transform =
        `translate3d(${distance}px, 0, 0) rotate(${rotation}deg)`
      this.likeStampTarget.style.opacity = distance > 0 ? strength : 0
      this.dislikeStampTarget.style.opacity = distance < 0 ? strength : 0
    })
  }

  cancelDragFrame() {
    if (this.dragFrame != null) window.cancelAnimationFrame(this.dragFrame)
    this.dragFrame = null
  }

  finish(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return

    const distance = event.clientX - this.startX

    if (distance >= this.thresholdValue) {
      this.throwCard("right")
    } else if (distance <= -this.thresholdValue) {
      this.throwCard("left")
    } else {
      this.resetCard()
    }
  }

  cancel(event) {
    if (!this.dragging || event.pointerId !== this.pointerId) return
    this.resetCard()
  }

  choose(event) {
    event.preventDefault()
    if (this.submitting || this.dragging) return
    this.throwCard(event.currentTarget === this.likeButtonTarget ? "right" : "left")
  }

  throwCard(direction) {
    if (this.submitting) return

    this.cancelDragFrame()
    this.dragging = false
    this.pointerId = null
    this.submitting = true
    this.cardTarget.classList.remove("is-dragging")

    const distance = direction === "right" ? "120vw" : "-120vw"
    const rotation = direction === "right" ? "24deg" : "-24deg"
    const duration = this.reducedMotion ? 0 : 180
    this.animationEndsAt = performance.now() + duration
    this.cardTarget.style.transition = `transform ${duration}ms cubic-bezier(.22, 1, .36, 1)`
    this.cardTarget.style.transform = `translateX(${distance}) rotate(${rotation})`
    if (this.hasPreviewTarget) this.previewTarget.classList.add("is-revealed")
    this.likeButtonTarget.setAttribute("aria-disabled", "true")
    this.dislikeButtonTarget.setAttribute("aria-disabled", "true")

    // Save while the card is moving, not after its animation has ended.
    const button = direction === "right" ? this.likeButtonTarget : this.dislikeButtonTarget
    this.pendingTimer = window.setTimeout(() => {
      if (this.hasStatusTarget) this.statusTarget.textContent = "Saving your choice…"
    }, 350)
    button.form.requestSubmit(button)
  }

  beforeRender(event) {
    if (!this.submitting || !this.animationEndsAt) return
    // The server still decides which card comes next. When it agrees with the
    // already visible preview, keep that exact DOM/image instead of repainting it.
    const incomingBody = event.detail.newBody
    const incomingDeck = incomingBody?.querySelector("[data-swipe-deck-key]")
    const incomingCard = incomingDeck?.querySelector('[data-swipe-target="card"]')
    const preview = this.hasPreviewTarget ? this.previewTarget : null
    if (preview?.dataset.swipeCardId &&
        incomingDeck?.dataset.swipeDeckKey === this.element.dataset.swipeDeckKey &&
        incomingCard?.dataset.swipeCardId === preview.dataset.swipeCardId &&
        !incomingBody.querySelector(".flash-stack")) {
      const defaultRender = event.detail.render
      event.detail.render = (currentBody, newBody) => {
        if (!this.element.isConnected || !currentBody.contains(this.element) ||
            !this.promotePreview(incomingDeck, incomingCard, preview)) {
          return defaultRender(currentBody, newBody)
        }
      }
    }

    const remaining = this.animationEndsAt - performance.now()
    if (remaining <= 0 || typeof event.detail.resume !== "function") return

    // Fast responses must not cut the throw animation short.
    event.preventDefault()
    this.resumeRender = event.detail.resume
    this.renderTimer = window.setTimeout(() => this.finishRender(), remaining)
  }

  promotePreview(incomingDeck, incomingCard, preview) {
    const outgoing = this.cardTarget
    const progress = this.element.querySelector(".swipe-progress")
    const buttons = this.element.querySelector(".swipe-buttons")
    const newProgress = incomingDeck.querySelector(".swipe-progress")
    const newButtons = incomingDeck.querySelector(".swipe-buttons")
    const newStatus = incomingDeck.querySelector('[data-swipe-target="status"]')
    const nextPreview = incomingDeck.querySelector('[data-swipe-target="preview"]')
    if (!preview.isConnected || !progress || !buttons || !newProgress || !newButtons || !newStatus) return false

    // All changes happen in one render task. The shown photo stays connected;
    // there is no second image load, fade, or intermediate empty card.
    if (nextPreview) preview.before(nextPreview)
    preview.className = incomingCard.className
    preview.removeAttribute("inert")
    preview.removeAttribute("aria-hidden")
    preview.dataset.swipeTarget = "card"
    preview.setAttribute("data-action", incomingCard.getAttribute("data-action"))
    preview.prepend(...incomingCard.querySelectorAll(".swipe-stamp"))
    outgoing.remove()

    const notice = this.element.querySelector(".swipe-fallback-notice")
    const newNotice = incomingDeck.querySelector(".swipe-fallback-notice")
    if (notice && newNotice) notice.replaceWith(newNotice)
    else if (notice) notice.remove()
    else if (newNotice) progress.before(newNotice)
    progress.replaceWith(newProgress)
    buttons.replaceWith(newButtons)
    if (this.hasStatusTarget) this.statusTarget.textContent = newStatus.textContent

    window.clearTimeout(this.pendingTimer)
    this.animationEndsAt = null
    this.dragging = false
    this.pointerId = null
    this.submitting = false
    return true
  }

  finishRender() {
    const resume = this.resumeRender
    this.resumeRender = null
    if (resume) resume()
  }

  submitted(event) {
    window.clearTimeout(this.pendingTimer)
    if (event.detail.success) return
    this.submitting = false
    if (!this.hasCardTarget) return

    this.likeButtonTarget.removeAttribute("aria-disabled")
    this.dislikeButtonTarget.removeAttribute("aria-disabled")
    if (this.hasPreviewTarget) this.previewTarget.classList.remove("is-revealed")
    this.resetCard()
    if (this.hasStatusTarget) this.statusTarget.textContent = "Couldn't save. Please try again."
  }

  resetCard() {
    this.cancelDragFrame()
    this.dragging = false
    this.pointerId = null
    this.cardTarget.classList.remove("is-dragging")
    const duration = this.reducedMotion ? 0 : 300
    this.cardTarget.style.transition = `transform ${duration}ms cubic-bezier(.22, 1, .36, 1)`
    this.cardTarget.style.transform = ""
    this.likeStampTarget.style.opacity = 0
    this.dislikeStampTarget.style.opacity = 0

  }

  get reducedMotion() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }

  disconnect() {
    this.cancelDragFrame()
    window.clearTimeout(this.pendingTimer)
    window.clearTimeout(this.renderTimer)
    this.finishRender()
  }
}
