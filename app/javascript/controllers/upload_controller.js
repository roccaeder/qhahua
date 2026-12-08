import { Controller } from "@hotwired/stimulus"
import { DirectUpload } from "@rails/activestorage"

// Sube el Excel directo a R2 y después envía el formulario solo con la
// referencia firmada del archivo: los MB nunca pasan por Rails.
export default class extends Controller {
  static targets = ["input", "signedId", "progress", "error", "submit"]
  static values = {
    url: String,
    maxBytes: Number,
    extension: String,
    wrongType: String,
    tooLarge: String,
    failed: String
  }

  upload(event) {
    // Segunda vuelta: el archivo ya está en R2 y el formulario sigue su curso.
    if (this.signedIdTarget.value) return

    event.preventDefault()
    const file = this.inputTarget.files[0]
    const problem = this.#problemWith(file)
    if (problem) return this.#showError(problem)

    this.#setBusy(true)
    new DirectUpload(file, this.urlValue, this).create((error, blob) => {
      if (error) return this.#fail()

      this.signedIdTarget.value = blob.signed_id
      this.element.requestSubmit()
    })
  }

  // Al elegir otro archivo se olvida la subida anterior.
  reset() {
    this.signedIdTarget.value = ""
    this.errorTarget.hidden = true
  }

  // DirectUpload la llama con la petición que sube el archivo a R2.
  directUploadWillStoreFileWithXHR(request) {
    request.upload.addEventListener("progress", ({ loaded, total }) => {
      this.progressTarget.value = Math.round((loaded / total) * 100)
    })
  }

  #problemWith(file) {
    if (!file.name.toLowerCase().endsWith(this.extensionValue)) return this.wrongTypeValue
    if (file.size > this.maxBytesValue) return this.tooLargeValue
    return null
  }

  #fail() {
    this.#setBusy(false)
    this.#showError(this.failedValue)
  }

  #showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = false
  }

  #setBusy(busy) {
    this.errorTarget.hidden = true
    this.progressTarget.hidden = !busy
    this.progressTarget.value = 0
    this.inputTarget.disabled = busy
    this.submitTarget.disabled = busy
  }
}
