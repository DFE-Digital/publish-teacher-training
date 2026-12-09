# frozen_string_literal: true

module Users
  class RecruitmentCycleMailer < GovukNotifyRails::Mailer
    def rollover(user:, recruitment_cycle:)
      notify(user, recruitment_cycle)
    end

    def publish_reminder(user:, recruitment_cycle:)
      notify(user, recruitment_cycle)
    end

    def cycle_open(user:, recruitment_cycle:)
      notify(user, recruitment_cycle)
    end

  private

    # All three emails use the same Notify template.
    def notify(user, recruitment_cycle)
      set_template(Settings.govuk_notify.recruitment_cycle_email_template_id)
      set_personalisation(
        first_name: user.first_name,
        cycle_year_range: recruitment_cycle.year_range,
      )

      mail(to: user.email)
    end
  end
end
