# frozen_string_literal: true

module Users
  class RecruitmentCycleMailer < GovukNotifyRails::Mailer
    MAX_USER_INPUT_LENGTH = 200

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

    # All three emails use the same Notify template, which shows only the
    # subject and body. The copy is in the locale file and the views.
    def notify(user, recruitment_cycle)
      @first_name = sanitize_for_notify(user.first_name)
      @cycle_year_range = recruitment_cycle.year_range
      @schedule_by = Find::CycleTimetable.schedule_courses_by(recruitment_cycle.year).to_fs(:day_and_month)
      @publish_url = Settings.publish_url
      @rollover_guidance_url = roll_over_courses_to_a_new_recruitment_cycle_url(host: Settings.publish_url)

      set_template(Settings.govuk_notify.recruitment_cycle_email_template_id)
      set_personalisation(
        subject: t(".subject", schedule_by: @schedule_by, cycle_year_range: @cycle_year_range),
        body: render_to_string("users/recruitment_cycle_mailer/#{action_name}", layout: false),
      )

      mail(to: user.email)
    end

    # Notify renders the body as markdown, so remove the characters that make
    # links, headings and line breaks. The same rule as EmailAlertMailer.
    def sanitize_for_notify(text)
      return text if text.blank?

      text.gsub(/[\[\]()\n\r#^]/, "").truncate(MAX_USER_INPUT_LENGTH)
    end
  end
end
