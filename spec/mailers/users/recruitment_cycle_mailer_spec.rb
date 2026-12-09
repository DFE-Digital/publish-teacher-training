# frozen_string_literal: true

require "rails_helper"

RSpec.describe Users::RecruitmentCycleMailer do
  let(:user) { create(:user, first_name: "Ada") }
  let(:recruitment_cycle) { find_or_create(:recruitment_cycle) }

  describe "#rollover" do
    let(:mail) { described_class.rollover(user:, recruitment_cycle:) }

    it "uses the recruitment cycle email template" do
      expect(mail.govuk_notify_template).to eq(Settings.govuk_notify.recruitment_cycle_email_template_id)
    end

    it "sends to the user" do
      expect(mail.to).to eq([user.email])
    end

    it "includes the first name and the cycle years" do
      expect(mail.govuk_notify_personalisation).to eq(
        first_name: "Ada",
        cycle_year_range: recruitment_cycle.year_range,
      )
    end
  end

  describe "#publish_reminder" do
    let(:mail) { described_class.publish_reminder(user:, recruitment_cycle:) }

    it "uses the recruitment cycle email template" do
      expect(mail.govuk_notify_template).to eq(Settings.govuk_notify.recruitment_cycle_email_template_id)
    end

    it "sends to the user" do
      expect(mail.to).to eq([user.email])
    end
  end

  describe "#cycle_open" do
    let(:mail) { described_class.cycle_open(user:, recruitment_cycle:) }

    it "uses the recruitment cycle email template" do
      expect(mail.govuk_notify_template).to eq(Settings.govuk_notify.recruitment_cycle_email_template_id)
    end

    it "sends to the user" do
      expect(mail.to).to eq([user.email])
    end
  end
end
