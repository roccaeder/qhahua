import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Mientras el lote se procesa, pide su avance cada POLL_MS y Turbo reemplaza
// los bloques de la pantalla. El bloque nuevo trae su propio controlador:
// cuando el lote termina llega con active = false y deja de preguntar.
const POLL_MS = 2000

export default class extends Controller {
  static values = { url: String, active: Boolean }

  connect() {
    if (this.activeValue) this.#schedule()
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  #schedule() {
    this.timer = setTimeout(() => this.#refresh(), POLL_MS)
  }

  async #refresh() {
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "text/vnd.turbo-stream.html" } })
      if (!response.ok) throw new Error(response.statusText)
      Turbo.renderStreamMessage(await response.text())
    } catch {
      // Sin conexión por un momento: se vuelve a intentar.
      if (this.element.isConnected) this.#schedule()
    }
  }
}
