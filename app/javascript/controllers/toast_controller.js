import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    // Usamos window.bootstrap porque importmap apunta a bootstrap.min.js
    const toast = new window.bootstrap.Toast(this.element, { delay: 4000 })
    toast.show()

    this.element.addEventListener("hidden.bs.toast", () => {
      this.element.remove()
    })
  }
}

