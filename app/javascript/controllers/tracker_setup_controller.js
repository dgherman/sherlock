import { Controller } from "@hotwired/stimulus"

// The tracker setup's two questions (admin/sites/setups/_form). The admin's stats only come from the user
// script while members' do, the key field shows while a key is needed (theirs, or for the opt-in link), and
// a warning shows when the change stops members' updates.
export default class extends Controller {
  static targets = ["key", "changed", "scriptYou"]
  static values = { availability: String, keyOwner: String }

  connect() {
    this.update()
  }

  update() {
    const keyOwner = this.checked("key_owner")
    if (this.hasScriptYouTarget) {
      const script = this.scriptYouTarget
      script.disabled = keyOwner !== "user_script"
      script.closest("label").classList.toggle("opacity-55", script.disabled)
      script.closest("label").classList.toggle("cursor-not-allowed", script.disabled)
      if (script.disabled && script.checked) {
        script.checked = false
        const key = this.element.querySelector('input[name="you"][value="key"]')
        if (key && !key.disabled) key.checked = true
      }
    }

    const you = this.checked("you")
    if (this.hasKeyTarget) this.keyTarget.hidden = !(you === "key" || keyOwner === "instance")
    if (this.hasChangedTarget) {
      this.changedTarget.hidden = this.checked("availability") === this.availabilityValue && keyOwner === this.keyOwnerValue
    }
  }

  checked(name) {
    return this.element.querySelector(`input[name="${name}"]:checked`)?.value
  }
}
