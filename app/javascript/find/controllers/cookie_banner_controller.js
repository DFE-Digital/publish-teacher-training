import { Controller } from '@hotwired/stimulus'

export default class extends Controller {
  static targets = ['question', 'granted', 'denied']
  static values = { claritySrc: String }

  async submit (event) {
    const submitter = event.submitter
    if (!submitter) return

    event.preventDefault()
    if (this.saving) return
    this.saving = true

    const body = new FormData(this.element)
    body.append(submitter.name, submitter.value)

    const response = await fetch(this.element.action, {
      method: 'POST',
      body,
      headers: {
        Accept: 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name="csrf-token"]')?.content || ''
      }
    }).catch(() => null)

    this.saving = false
    if (!response) return

    if (!response.ok) {
      this.submitWithoutJavaScript(submitter)
      return
    }

    if (submitter.name === 'hide') {
      this.element.hidden = true
      return
    }

    if (submitter.value === 'granted') this.loadClarity()
    this.confirm(submitter.value)
  }

  submitWithoutJavaScript (submitter) {
    const choice = document.createElement('input')
    choice.type = 'hidden'
    choice.name = submitter.name
    choice.value = submitter.value
    this.element.appendChild(choice)
    this.element.submit()
  }

  loadClarity () {
    if (!this.claritySrcValue) return

    const script = document.createElement('script')
    script.src = this.claritySrcValue
    script.dataset.analyticsConsent = 'granted'
    document.head.appendChild(script)
  }

  confirm (consent) {
    const confirmation = consent === 'granted' ? this.grantedTarget : this.deniedTarget
    this.questionTarget.hidden = true
    confirmation.hidden = false
    confirmation.focus()
  }
}
