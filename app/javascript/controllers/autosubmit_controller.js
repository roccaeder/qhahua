import { Controller } from "@hotwired/stimulus"

// Envía el formulario apenas cambia un selector, sin botón aparte.
// Con confirm, pregunta antes; si la persona cancela, el selector vuelve al
// valor con el que se cargó la página.
export default class extends Controller {
  static values = { confirm: String }

  submit(event) {
    if (this.confirmValue && !window.confirm(this.confirmValue)) {
      const original = [...event.target.options].find((option) => option.defaultSelected)
      if (original) event.target.value = original.value
      return
    }
    this.element.requestSubmit()
  }
}
