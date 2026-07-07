// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import { Socket } from "phoenix"
import { hooks as colocatedHooks } from "phoenix-colocated/sendfire"
import { LiveSocket } from "phoenix_live_view"
import topbar from "../vendor/topbar"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// ── SendFire UI behavior (replaces Alpine.js from the Laravel app) ──────────

// Mobile navigation menu toggle
document.addEventListener("click", (e) => {
  const trigger = e.target.closest("[data-mobile-menu-trigger]")
  if (trigger) {
    const nav = trigger.closest("nav")
    const menu = nav.querySelector("[data-mobile-menu]")
    const closedIcon = nav.querySelector("[data-menu-icon-closed]")
    const openIcon = nav.querySelector("[data-menu-icon-open]")
    const isOpen = !menu.classList.contains("hidden")
    menu.classList.toggle("hidden", isOpen)
    if (closedIcon && openIcon) {
      closedIcon.classList.toggle("hidden", !isOpen)
      closedIcon.classList.toggle("inline-flex", isOpen)
      openIcon.classList.toggle("hidden", isOpen)
      openIcon.classList.toggle("inline-flex", !isOpen)
    }
    return
  }

  // Dropdown menus (user menu, message actions, etc.)
  const dropdownTrigger = e.target.closest("[data-dropdown-trigger]")
  if (dropdownTrigger) {
    const dropdown = dropdownTrigger.closest("[data-dropdown]")
    const menu = dropdown.querySelector("[data-dropdown-menu]")
    menu.classList.toggle("hidden")
    return
  }

  // Close open dropdowns when clicking outside
  document.querySelectorAll("[data-dropdown] [data-dropdown-menu]:not(.hidden)").forEach((menu) => {
    if (!menu.closest("[data-dropdown]").contains(e.target)) {
      menu.classList.add("hidden")
    }
  })

  // Modal open/close (used by profile delete confirmation)
  const modalOpen = e.target.closest("[data-modal-open]")
  if (modalOpen) {
    const modal = document.getElementById(modalOpen.dataset.modalOpen)
    if (modal) modal.classList.remove("hidden")
    return
  }

  const modalClose = e.target.closest("[data-modal-close]")
  if (modalClose) {
    const modal = modalClose.closest("[data-modal]")
    if (modal) modal.classList.add("hidden")
  }
})

document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    document.querySelectorAll("[data-modal]:not(.hidden)").forEach((m) => m.classList.add("hidden"))
    document
      .querySelectorAll("[data-dropdown] [data-dropdown-menu]:not(.hidden)")
      .forEach((m) => m.classList.add("hidden"))
  }
})

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

