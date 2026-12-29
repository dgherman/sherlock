import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  submit() {
    this.element.requestSubmit()
  }

  // For date fields, on blur or Enter. Firefox fires change on every pick, and a reload then cuts its open
  // calendar off from the field.
  submitChanged({ target }) {
    if (target.value !== target.defaultValue) this.submit()
  }
}
