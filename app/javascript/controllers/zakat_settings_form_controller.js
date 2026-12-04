import { Controller } from "@hotwired/stimulus";

// Shows only the nisab fields that apply to the chosen nisab: the amount for
// a fixed nisab, and the metal and purity (purity for gold only) for a nisab
// based on today's metal price.
export default class extends Controller {
  static targets = [
    "choice",
    "standard",
    "metalFields",
    "goldFields",
    "manualFields",
  ];

  connect() {
    this.update();
  }

  update() {
    const selected = this.choiceTargets.find((input) => input.checked)?.value;
    const metal = selected === "metal_price";
    const gold = this.standardTarget.value === "gold";

    this.#toggle(this.manualFieldsTarget, selected === "manual_amount");
    this.#toggle(this.metalFieldsTarget, metal);
    this.#toggle(this.goldFieldsTarget, metal && gold);
  }

  #toggle(element, visible) {
    element.hidden = !visible;
  }
}
