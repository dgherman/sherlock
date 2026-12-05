import { Controller } from "@hotwired/stimulus"

// The install and update buttons open the script in a new tab, where the script manager takes over and
// leaves the script's source behind. Each time this tab shows again, a dialog offers to reload it: the
// manager only runs a new script on pages loaded after it was installed, and then the steps check
// themselves off. Reloading also closes the tab with the source.
export default class extends Controller {
  static targets = ["dialog"]

  open(event) {
    const tab = window.open(event.currentTarget.href, "_blank")
    if (!tab) return

    event.preventDefault()
    this.tab = tab
    document.addEventListener("visibilitychange", this.returned)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.returned)
  }

  returned = () => {
    if (document.visibilityState === "visible" && !this.dialogTarget.open) this.dialogTarget.showModal()
  }

  dismiss() {
    this.dialogTarget.close()
  }

  reload() {
    this.tab.close()
    location.reload()
  }
}
