import { Controller } from "@hotwired/stimulus"
import qrcode from "qrcode-generator"

const svgNS = "http://www.w3.org/2000/svg"

function shape(name, attrs) {
  const node = document.createElementNS(svgNS, name)
  for (const [key, value] of Object.entries(attrs)) node.setAttribute(key, value)
  return node
}

function drawCode(url, correction) {
  const code = qrcode(0, correction)
  code.addData(new URL(url).href)
  code.make()
  const n = code.getModuleCount()
  const svg = shape("svg", { viewBox: `-4 -4 ${n + 8} ${n + 8}`, "aria-hidden": true })
  // Preserve the 7:5:3 finder geometry and all timing/alignment modules.
  const corners = [[0, 0], [n - 7, 0], [0, n - 7]]
  let modules = ""
  for (let y = 0; y < n; y++) {
    for (let x = 0; x < n; x++) {
      if (!code.isDark(y, x)) continue
      if (corners.some(([a, b]) => x >= a && x < a + 7 && y >= b && y < b + 7)) continue
      modules += `M${x} ${y}h1v1h-1z`
    }
  }
  svg.append(shape("path", { d: modules, fill: "currentColor", "shape-rendering": "crispEdges" }))
  for (const [x, y] of corners) {
    for (const inset of [0, 1, 2]) {
      const size = 7 - 2 * inset
      svg.append(shape("rect", {
        x: x + inset, y: y + inset, width: size, height: size,
        rx: [1.45, 0.6, 0.55][inset], fill: inset === 1 ? "var(--qr-paper)" : "var(--qr-finder)"
      }))
    }
  }
  return svg
}

export default class extends Controller {
  static targets = ["canvas"]
  static values = { url: String }

  urlValueChanged(url) {
    // Public install cards are often shared as compressed screenshots.
    const correction = this.element.classList.contains("themed-qrcode--compact") ? "Q" : "M"
    this.canvasTarget.replaceChildren(drawCode(url, correction))
  }
}
