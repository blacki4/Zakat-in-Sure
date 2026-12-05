import { Controller } from "@hotwired/stimulus";

// Reads the Zakat answer aloud with the browser's own speech engine, so no
// text leaves the device. Only the answer itself is read, never the Qur'an
// or hadith in the evidence. The button stays hidden when the browser has no
// voice for the page's language.
export default class extends Controller {
  static targets = ["text", "button"];
  static values = { lang: String };

  connect() {
    if (!("speechSynthesis" in window)) return;

    this.showIfVoiceExists = this.showIfVoiceExists.bind(this);
    this.showIfVoiceExists();
    window.speechSynthesis.addEventListener("voiceschanged", this.showIfVoiceExists);
  }

  disconnect() {
    if (!("speechSynthesis" in window)) return;

    window.speechSynthesis.removeEventListener("voiceschanged", this.showIfVoiceExists);
    this.stop();
  }

  toggle() {
    if (window.speechSynthesis.speaking) {
      this.stop();
      return;
    }

    const text = this.textTargets
      .map((element) => element.textContent.trim())
      .filter(Boolean)
      .join(". ");
    const utterance = new SpeechSynthesisUtterance(text);
    utterance.voice = this.voice();
    utterance.lang = utterance.voice?.lang || this.langValue;
    utterance.rate = 0.9;
    utterance.onend = () => this.setPressed(false);
    utterance.onerror = () => this.setPressed(false);

    this.setPressed(true);
    window.speechSynthesis.speak(utterance);
  }

  stop() {
    window.speechSynthesis.cancel();
    this.setPressed(false);
  }

  showIfVoiceExists() {
    if (this.hasButtonTarget) this.buttonTarget.hidden = !this.voice();
  }

  voice() {
    const lang = this.langValue.toLowerCase();
    return window.speechSynthesis
      .getVoices()
      .find((voice) => voice.lang.toLowerCase().startsWith(lang));
  }

  setPressed(pressed) {
    if (this.hasButtonTarget) this.buttonTarget.setAttribute("aria-pressed", pressed);
  }
}
