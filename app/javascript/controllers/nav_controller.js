import { Controller } from "@hotwired/stimulus"

// Menú lateral en pantallas angostas. En escritorio está siempre visible.
export default class extends Controller {
  static targets = ["button", "panel"]

  toggle() {
    this.#set(!this.#isOpen)
  }

  close() {
    if (!this.#isOpen) return

    const focusWasInside = this.panelTarget.contains(document.activeElement)
    this.#set(false)
    if (focusWasInside) this.buttonTarget.focus()
  }

  get #isOpen() {
    return this.element.hasAttribute("data-open")
  }

  #set(open) {
    this.element.toggleAttribute("data-open", open)
    this.buttonTarget.setAttribute("aria-expanded", open)
    if (open) this.panelTarget.querySelector("a, summary, button")?.focus()
  }
}
