import { Controller } from "@hotwired/stimulus"

// Turns the share card's SVG into a PNG at the card's own size. The SVG carries its font and icons,
// since an SVG drawn as an image loads nothing else.
export default class extends Controller {
  static targets = ["card", "copy", "preset"]
  static values = { filename: String }

  copyTargetConnected(button) {
    button.hidden = !window.ClipboardItem
  }

  customPeriod() {
    if (this.hasPresetTarget) this.presetTarget.remove()
  }

  async download() {
    const url = URL.createObjectURL(await this.png())
    Object.assign(document.createElement("a"), { href: url, download: this.filenameValue }).click()
    setTimeout(() => URL.revokeObjectURL(url))
  }

  async copy() {
    // Safari only lets the click write to the clipboard if the image is still a promise then.
    await navigator.clipboard.write([new ClipboardItem({ "image/png": this.png() })])
    window.dispatchEvent(new CustomEvent("toast:show", { detail: { message: "Image copied." } }))
  }

  async png() {
    const card = this.cardTarget
    const image = new Image()
    image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(new XMLSerializer().serializeToString(card))}`
    await image.decode()

    const canvas = document.createElement("canvas")
    canvas.width = card.width.baseVal.value
    canvas.height = card.height.baseVal.value
    // Drawn on the CPU: a member's Firefox on Linux lost everything before the SVG's first mask or filter,
    // which looks like its GPU canvas.
    canvas.getContext("2d", { willReadFrequently: true }).drawImage(image, 0, 0)
    return new Promise((resolve) => canvas.toBlob(resolve, "image/png"))
  }
}
