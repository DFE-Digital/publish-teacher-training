# frozen_string_literal: true

class CandidateMailer < GovukNotifyRails::Mailer
  def account_deleted(email_address)
    set_template(Settings.govuk_notify.candidate_account_deleted_template_id)
    set_personalisation(
      subject: t(".subject"),
      body: render_to_string("candidate_mailer/account_deleted", layout: false),
    )

    mail(to: email_address)
  end

  def inactivity_warning(candidate)
    set_template(Settings.govuk_notify.candidate_inactivity_warning_template_id)
    set_personalisation(
      subject: t(".subject"),
      body: render_to_string("candidate_mailer/inactivity_warning", layout: false),
    )

    mail(to: candidate.email_address)
  end
end
