# frozen_string_literal: true

require "rails_helper"

RSpec.describe Users::RecruitmentCycleMailer do
  let(:user) { create(:user, first_name: "Ada") }
  let(:recruitment_cycle) { find_or_create(:recruitment_cycle, year: 2027) }

  shared_examples "a recruitment cycle email" do |greeting:|
    it "uses the recruitment cycle email template" do
      expect(mail.govuk_notify_template).to eq(Settings.govuk_notify.recruitment_cycle_email_template_id)
    end

    it "sends to the user" do
      expect(mail.to).to eq([user.email])
    end

    it "greets the user and links to Publish" do
      expect(mail.govuk_notify_personalisation[:body]).to include(
        "#{greeting} Ada,",
        "[Sign in to Publish teacher training courses (Publish)](#{Settings.publish_url})",
        "* check and edit rolled over courses",
        "If you need help, contact us at becomingateacher@digital.education.gov.uk",
      )
    end
  end

  describe "#rollover" do
    let(:mail) { described_class.rollover(user:, recruitment_cycle:) }

    it_behaves_like "a recruitment cycle email", greeting: "Hello"

    it "has the date to schedule by in the subject" do
      expect(mail.govuk_notify_personalisation[:subject])
        .to eq("Action required by 28 September: check and schedule your teacher training courses in Publish")
    end

    it "gives the cycle, the date to schedule by and the guidance" do
      expect(mail.govuk_notify_personalisation[:body]).to include(
        "You can now schedule your teacher training courses for the 2026 to 2027 recruitment cycle.",
        "If you schedule your courses by 28 September then they will appear",
        "select ‘2026 to 2027’",
        "[guidance on rolling over courses to a new recruitment cycle](#{Settings.publish_url}/how-to-use-this-service/roll-over-courses-to-a-new-recruitment-cycle)",
      )
    end
  end

  describe "#publish_reminder" do
    let(:mail) { described_class.publish_reminder(user:, recruitment_cycle:) }

    it_behaves_like "a recruitment cycle email", greeting: "Dear"

    it "has the date to schedule by in the subject" do
      expect(mail.govuk_notify_personalisation[:subject]).to eq("Schedule your courses by 28 September")
    end

    it "gives the date to schedule by and the cycle" do
      expect(mail.govuk_notify_personalisation[:body]).to include(
        "Schedule your courses on Publish by 28 September.",
        "select ‘2026 to 2027’",
      )
    end
  end

  describe "#cycle_open" do
    let(:mail) { described_class.cycle_open(user:, recruitment_cycle:) }

    it_behaves_like "a recruitment cycle email", greeting: "Dear"

    it "has the cycle in the subject" do
      expect(mail.govuk_notify_personalisation[:subject])
        .to eq("The 2026 to 2027 recruitment cycle is now open: publish your courses")
    end

    it "gives the cycle that has opened" do
      expect(mail.govuk_notify_personalisation[:body])
        .to include("Candidates can now view courses for the 2026 to 2027 recruitment cycle on Find teacher training courses (Find).")
    end
  end

  it "removes markdown from the first name" do
    user.update!(first_name: "[Ada](https://example.com)\n# Heading")

    body = described_class.rollover(user:, recruitment_cycle:).govuk_notify_personalisation[:body]

    expect(body).to include("Hello Adahttps://example.com Heading,")
  end
end
