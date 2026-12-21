import { Controller } from "@hotwired/stimulus"

// Splits the schedule-a-read form into steps: what kind of read, its details,
// then the meetup. It's still one form, so a failed save re-renders every
// field; the server picks the step to reopen (startStep). Each Continue checks
// that step's required fields first, so mistakes surface where they're made
// rather than after a long scroll to the submit button.
export default class extends Controller {
  static targets = ["step", "indicator", "typeSection", "back", "next", "submit", "status", "stepError"]
  static values = {
    startStep: { type: String, default: "type" },
    statusTemplate: String
  }

  connect() {
    this.names = this.stepTargets.map((step) => step.dataset.step)
    this.show(Math.max(this.names.indexOf(this.startStepValue), 0), { focus: false })
    this.selectType()
  }

  next() {
    if (!this.validate(this.current)) return
    this.show(this.current + 1)
  }

  back() {
    this.show(this.current - 1)
  }

  // Stepper items jump back to a finished step; going forward runs the checks.
  jump(event) {
    const index = Number(event.currentTarget.dataset.index)
    if (index < this.current) this.show(index)
  }

  // Enter in a field submits the form natively; before the last step that
  // should mean "continue", not "save half a read".
  submit(event) {
    if (this.current === this.stepTargets.length - 1) {
      if (!this.validate(this.current)) event.preventDefault()
      return
    }
    event.preventDefault()
    this.next()
  }

  selectType() {
    const type = this.selectedType
    this.typeSectionTargets.forEach((section) => {
      section.hidden = section.dataset.type !== type
    })
  }

  get selectedType() {
    return this.element.querySelector("input[name='selection_type']:checked")?.value || "book"
  }

  show(index, { focus = true } = {}) {
    if (index < 0 || index >= this.stepTargets.length) return
    this.current = index

    this.stepTargets.forEach((step, i) => { step.hidden = i !== index })
    this.indicatorTargets.forEach((item, i) => {
      item.dataset.state = i < index ? "done" : i === index ? "current" : "upcoming"
      item.disabled = i >= index
      if (i === index) item.setAttribute("aria-current", "step")
      else item.removeAttribute("aria-current")
    })

    const last = index === this.stepTargets.length - 1
    this.backTarget.hidden = index === 0
    this.nextTarget.hidden = last
    this.submitTarget.hidden = !last
    this.clearError()

    if (this.hasStatusTarget) {
      this.statusTarget.textContent = this.statusTemplateValue
        .replace("%{current}", index + 1)
        .replace("%{total}", this.stepTargets.length)
    }

    if (focus) {
      this.element.scrollIntoView({ block: "start", behavior: this.reducedMotion ? "auto" : "smooth" })
      const heading = [...this.stepTargets[index].querySelectorAll("[data-step-heading]")]
        .find((element) => !this.isHiddenByType(element))
      heading?.focus({ preventScroll: true })
    }
  }

  // Required fields carry data-wizard-required with the message to show;
  // groups that need N filled inputs carry data-wizard-min-filled.
  validate(index) {
    const step = this.stepTargets[index]
    const problems = []
    let firstInvalid = null

    step.querySelectorAll("[data-wizard-required]").forEach((field) => {
      if (this.isHiddenByType(field) || field.value.trim() !== "") return
      problems.push(field.dataset.wizardRequired)
      firstInvalid ||= this.focusTargetFor(field)
    })

    step.querySelectorAll("[data-wizard-min-filled]").forEach((group) => {
      if (this.isHiddenByType(group)) return
      const inputs = [...group.querySelectorAll("[data-wizard-option]")]
        .filter((input) => !input.closest("[data-dynamic-nested-fields-wrapper]")?.classList.contains("hidden"))
      const filled = inputs.filter((input) => input.value.trim() !== "")
      if (filled.length >= Number(group.dataset.wizardMinFilled)) return
      problems.push(group.dataset.wizardMinMessage)
      firstInvalid ||= inputs.find((input) => input.value.trim() === "") || inputs[0]
    })

    if (problems.length === 0) {
      this.clearError()
      return true
    }

    this.showError(step, problems)
    firstInvalid?.focus()
    return false
  }

  isHiddenByType(element) {
    const section = element.closest("[data-schedule-wizard-target~='typeSection']")
    return section ? section.hidden : false
  }

  // The date picker keeps its real input hidden; focus the field people see.
  // A hidden book_id names its search box in data-wizard-focus.
  focusTargetFor(field) {
    if (field.dataset.wizardFocus) return document.getElementById(field.dataset.wizardFocus) || field
    if (field.type === "hidden" || field.classList.contains("hidden")) {
      return document.getElementById(`${field.id}_display`) || field
    }
    return field
  }

  showError(step, problems) {
    const box = step.querySelector("[data-schedule-wizard-target~='stepError']")
    if (!box) return
    const list = document.createElement("ul")
    list.className = "list-disc ps-5 space-y-1"
    problems.forEach((problem) => {
      const item = document.createElement("li")
      item.textContent = problem
      list.appendChild(item)
    })
    box.replaceChildren(list)
    box.hidden = false
  }

  clearError() {
    this.stepErrorTargets.forEach((box) => {
      box.hidden = true
      box.replaceChildren()
    })
  }

  get reducedMotion() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }
}
