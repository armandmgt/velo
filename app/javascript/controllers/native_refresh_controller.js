import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Hotwire Native gives each tab its own web view. While a tab is not the
// visible one the OS suspends its web view and tears down the ActionCable
// connection, so any Turbo Stream refresh broadcast sent while the tab was
// hidden is missed — and missed broadcasts are never replayed. The tab would
// otherwise show stale content (old stats, a missing activity) until manually
// reloaded.
//
// Bridge that gap, but only when it is needed: whenever the page becomes
// visible again after having been hidden for longer than `staleAfter`
// milliseconds, ask Turbo to refresh the current page. Refreshing on every
// reveal costs a full GET per tab switch, and on iOS Hotwire Native covers the
// web view with a screenshot until the render — a visible flicker. A quick
// switch back and forth is unlikely to have missed anything, so it is left
// alone. Because the layout sets `turbo-refresh-method: morph`, a refresh is a
// smooth in-place morph (scroll preserved). Only mounted inside the native
// shell; on the web the socket stays connected in background tabs so the live
// broadcast already suffices.
export default class extends Controller {
  static values = { staleAfter: { type: Number, default: 5 * 60 * 1000 } }

  connect() {
    this.hiddenAt = null
    this.onVisibilityChange = this.onVisibilityChange.bind(this)
    document.addEventListener("visibilitychange", this.onVisibilityChange)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisibilityChange)
  }

  onVisibilityChange() {
    if (document.visibilityState !== "visible") {
      this.hiddenAt = Date.now()
      return
    }

    const hiddenAt = this.hiddenAt
    this.hiddenAt = null
    if (hiddenAt === null || !this.isStale(hiddenAt, Date.now())) return

    Turbo.visit(window.location.href, { action: "replace" })
  }

  isStale(hiddenAt, now) {
    return now - hiddenAt >= this.staleAfterValue
  }
}
