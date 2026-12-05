import { Controller } from "@hotwired/stimulus"

// Shows the banner asking to install the user script (user_scripts/_prompt) when the script doesn't mark
// this browser as linked soon after the page loads. Closing it lasts in this browser. A browser where the
// script ran before waits longer, so a slow page doesn't flash the banner where the script is installed.
// The script shows the update banner itself; closing that one lasts until the next version.
const DISMISSED = "sherlock:user-script-prompt-dismissed"
const UPDATE_DISMISSED = "sherlock:user-script-update-dismissed"
const SEEN = "sherlock:user-script-seen"

export default class extends Controller {
  static targets = ["linked", "banner", "update"]
  static values = { version: String }

  connect() {
    // Only changes what needs changing: setting hidden again would wake the observer again.
    this.observer = new MutationObserver(() => {
      if (!this.updateTarget.hidden && localStorage.getItem(UPDATE_DISMISSED) === this.versionValue) this.updateTarget.hidden = true
      if (this.linkedTarget.hidden) return
      localStorage.setItem(SEEN, "1")
      clearTimeout(this.timer)
      if (!this.bannerTarget.hidden) this.bannerTarget.hidden = true
    })
    this.observer.observe(this.element, { attributes: true, attributeFilter: ["hidden"], subtree: true })
    if (localStorage.getItem(DISMISSED)) return

    const wait = localStorage.getItem(SEEN) ? 3000 : 800
    this.timer = setTimeout(() => { if (this.linkedTarget.hidden) this.bannerTarget.hidden = false }, wait)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.observer?.disconnect()
  }

  dismiss() {
    localStorage.setItem(DISMISSED, "1")
    this.bannerTarget.hidden = true
  }

  dismissUpdate() {
    localStorage.setItem(UPDATE_DISMISSED, this.versionValue)
    this.updateTarget.hidden = true
  }
}
