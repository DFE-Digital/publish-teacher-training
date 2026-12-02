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
end
