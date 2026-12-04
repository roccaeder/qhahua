import { Controller } from "@hotwired/stimulus"

// Botón para mostrar u ocultar lo que se escribe en un campo de contraseña.
export default class extends Controller {
  static targets = ["input", "button"]
  static values = { show: String, hide: String }

  toggle() {
    this.#reveal(this.inputTarget.type === "password")
  }

  // Antes de que Turbo guarde la página en caché.
  conceal() {
    this.#reveal(false)
  }

  #reveal(visible) {
    this.inputTarget.type = visible ? "text" : "password"
    this.buttonTarget.textContent = visible ? this.hideValue : this.showValue
    this.buttonTarget.setAttribute("aria-pressed", visible)
  }
}
