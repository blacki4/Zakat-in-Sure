import { Controller } from "@hotwired/stimulus";

// Watches a lazily loaded Zakat section. While it loads for longer than
// `slowAfter` ms it adds a "still working" note; if the request fails (no
// network, timeout, or a response without the section) it swaps in a retry
// card, and Retry loads the section again.
export default class extends Controller {
  static targets = ["frame", "slow", "error"];
  static values = { slowAfter: { type: Number, default: 8000 } };

  connect() {
    this.loadingHTML = this.frameTarget.innerHTML;
  }

  disconnect() {
    this.clearTimer();
  }

  started() {
    this.clearTimer();
    this.timer = setTimeout(() => this.showSlow(), this.slowAfterValue);
  }

  loaded() {
    this.clearTimer();
  }

  // A response that holds no matching frame, e.g. a proxy or gateway error.
  missing(event) {
    event.preventDefault();
    this.showError();
  }

  // No response at all: offline, DNS, connection reset.
  failed() {
    this.showError();
  }

  retry(event) {
    event.preventDefault();
    this.frameTarget.innerHTML = this.loadingHTML;
    this.frameTarget.reload();
  }

  showSlow() {
    if (this.frameTarget.querySelector("[data-zakat-frame-slow-note]")) return;

    const note = this.slowTarget.content.cloneNode(true);
    this.frameTarget.appendChild(note);
  }

  showError() {
    this.clearTimer();
    this.frameTarget.replaceChildren(this.errorTarget.content.cloneNode(true));
  }

  clearTimer() {
    if (this.timer) clearTimeout(this.timer);
    this.timer = null;
  }
}
