import { Controller } from "@hotwired/stimulus";

// Shows only the nisab fields that apply: metal and purity for a price-based
// nisab (purity for gold only), the amount for a fixed nisab.
export default class extends Controller {
  static targets = [
    "source",
    "standard",
    "metalFields",
    "goldFields",
    "manualFields",
  ];

  connect() {
    this.update();
  }

  update() {
    const manual = this.sourceTarget.value === "manual_amount";
    const gold = this.standardTarget.value === "gold";

    this.#toggle(this.metalFieldsTarget, !manual);
    this.#toggle(this.goldFieldsTarget, !manual && gold);
    this.#toggle(this.manualFieldsTarget, manual);
  }

  #toggle(element, visible) {
    element.hidden = !visible;
  }
}
