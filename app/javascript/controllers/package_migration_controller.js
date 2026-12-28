import { Controller } from "@hotwired/stimulus"

// Only the in-progress view has this link. Turbo replaces it on each update.
export default class extends Controller {
  connect() {
    this.timer = setInterval(() => {
      const frame = this.element.closest("turbo-frame")
      if (!document.hidden && frame && !frame.hasAttribute("busy")) this.element.click()
    }, 8000)
  }

  disconnect() {
    clearInterval(this.timer)
  }
}
