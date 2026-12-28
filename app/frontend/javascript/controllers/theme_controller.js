import { Controller } from "@hotwired/stimulus"
import { Zealot } from "./zealot"

export default class extends Controller {
  static targets = ["choice"]
  static values = {
    key: String,
    appearance: String,
    themes: Object
  }

  initialize() {
    this.setupColorSchemeQuery()
  }

  connect() {
    this.setupColorSchemeQuery()
    try {
      const mode = localStorage.getItem(this.keyValue)
      if (["light", "dark", "auto"].includes(mode)) this.override = mode
    } catch (_) {}
    this.colorSchemeQuery.addEventListener("change", this.boundColorSchemeChange)
    this.applyTheme()
  }

  setupColorSchemeQuery() {
    this.colorSchemeQuery ??= window.matchMedia("(prefers-color-scheme: dark)")
    this.boundColorSchemeChange ??= this.handleColorSchemeChange.bind(this)
  }

  disconnect() {
    this.colorSchemeQuery.removeEventListener("change", this.boundColorSchemeChange)
  }

  appearanceValueChanged() {
    this.applyTheme()
  }

  handleColorSchemeChange() {
    if (this.mode === "auto") {
      this.applyTheme()
    }
  }

  get mode() {
    return this.override || this.appearanceValue
  }

  changeAppearance(event) {
    this.override = event.currentTarget.dataset.appearance
    try { localStorage.setItem(this.keyValue, this.override) } catch (_) {}
    this.applyTheme()
    event.currentTarget.blur()
  }

  resetAppearance() {
    try { localStorage.removeItem(this.keyValue) } catch (_) {}
    this.override = null
  }

  applyTheme() {
    for (const button of this.choiceTargets) {
      const selected = button.dataset.appearance === this.mode
      button.setAttribute("aria-checked", String(selected))
      button.classList.toggle("d-menu-active", selected)
    }
    this.setZealotThemeMode()
    this.setGoodJobThemeMode()
  }

  setZealotThemeMode() {
    const appearance = this.mode
    const lightTheme = this.themesValue?.light
    const darkTheme = this.themesValue?.dark

    Zealot.log(`Fetching theme: ${appearance}, light: ${lightTheme}, dark: ${darkTheme}`)
    let activeTheme = null
    if (appearance === "auto") {
      activeTheme = Zealot.isDarkMode ? darkTheme : lightTheme
    } else if (appearance === "dark") {
      activeTheme = darkTheme
    } else if (appearance === "light") {
      activeTheme = lightTheme
    }

    if (activeTheme) {
      Zealot.log(`Setting theme to: ${activeTheme}`)
      document.documentElement.setAttribute("data-theme", activeTheme)
    }
  }

  setGoodJobThemeMode() {
    const appearance = this.mode
    const theme = appearance === "auto"
      ? (Zealot.isDarkMode ? "dark" : "light")
      : appearance

    Zealot.log(`Setting good_job theme to: ${theme}`)
    try {
      // GoodJob 4.24.2+ listens for storage events and applies the stored
      // theme to its dashboard iframe automatically.
      localStorage.setItem("good_job-theme", theme)
    } catch (_) {}
  }

  previewTheme(event) {
    const theme = event.target.value
    Zealot.log("Previewing theme:", theme)
    if (theme) {
      document.documentElement.setAttribute("data-theme", theme)
    }
  }
}
