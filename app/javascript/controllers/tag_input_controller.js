import { Controller } from "@hotwired/stimulus"

// A comma in the tag field commits the tag like Enter does: the form's regular
// submit saves the full list through the route's `update` action.
export default class extends Controller {
  commaSubmits(event) {
    if (event.key !== ",") return

    event.preventDefault()
    this.element.requestSubmit()
  }
}
