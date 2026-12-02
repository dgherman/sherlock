import { Controller } from "@hotwired/stimulus"

// A button that shows and hides the element named in its aria-controls, such as the row under an
// invite listing who joined with it.
export default class extends Controller {
  toggle({ currentTarget: button }) {
    const panel = document.getElementById(button.getAttribute("aria-controls"))
    panel.hidden = !panel.hidden
    button.setAttribute("aria-expanded", !panel.hidden)
  }
}
