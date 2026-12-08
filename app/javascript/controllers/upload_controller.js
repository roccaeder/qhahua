import { Controller } from "@hotwired/stimulus"
import { DirectUpload } from "@rails/activestorage"

// Sube el Excel directo a R2 en cuanto se elige o se suelta sobre la zona, y
// después envía el formulario solo con la referencia firmada del archivo:
// los MB nunca pasan por Rails.
export default class extends Controller {
  static targets = ["zone", "input", "signedId", "progress", "progressFill", "error"]
  static values = {
    url: String,
    maxBytes: Number,
    extension: String,
    wrongType: String,
    tooLarge: String,
    failed: String
  }

  // Al elegir un archivo (con el diálogo o soltándolo) empieza la subida.
  pick() {
    this.signedIdTarget.value = ""
    this.errorTarget.hidden = true
    if (this.inputTarget.files.length) this.element.requestSubmit()
  }

  dragOver(event) {
    event.preventDefault()
    this.zoneTarget.dataset.over = ""
  }

  dragLeave() {
    delete this.zoneTarget.dataset.over
  }

  drop(event) {
    event.preventDefault()
    this.dragLeave()
    if (this.inputTarget.disabled || !event.dataTransfer.files.length) return

    this.inputTarget.files = event.dataTransfer.files
    this.pick()
  }

  upload(event) {
    // Segunda vuelta: el archivo ya está en R2 y el formulario sigue su curso.
    if (this.signedIdTarget.value) return

    event.preventDefault()
    const file = this.inputTarget.files[0]
    if (!file) return
    const problem = this.#problemWith(file)
    if (problem) return this.#showError(problem)

    this.#setBusy(true)
    new DirectUpload(file, this.urlValue, this).create((error, blob) => {
      if (error) return this.#fail()

      this.signedIdTarget.value = blob.signed_id
      this.element.requestSubmit()
    })
  }

  // DirectUpload la llama con la petición que sube el archivo a R2.
  directUploadWillStoreFileWithXHR(request) {
    request.upload.addEventListener("progress", ({ loaded, total }) => this.#showProgress(Math.round((loaded / total) * 100)))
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
    this.inputTarget.value = ""
    this.errorTarget.textContent = message
    this.errorTarget.hidden = false
  }

  #showProgress(percent) {
    this.progressFillTarget.style.width = `${percent}%`
    this.progressTarget.setAttribute("aria-valuenow", percent)
  }

  #setBusy(busy) {
    this.errorTarget.hidden = true
    this.progressTarget.hidden = !busy
    this.#showProgress(0)
    this.inputTarget.disabled = busy
  }
}
