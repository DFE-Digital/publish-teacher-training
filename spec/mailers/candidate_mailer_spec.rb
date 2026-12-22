# frozen_string_literal: true

require "rails_helper"

describe CandidateMailer do
  describe "#account_deleted" do
    let(:mail) { described_class.account_deleted("candidate@example.com") }

    it "sends the account deleted confirmation to the given address" do
      expect(mail.govuk_notify_template).to eq(Settings.govuk_notify.candidate_account_deleted_template_id)
      expect(mail.to).to eq(["candidate@example.com"])
      expect(mail.govuk_notify_personalisation).to include(
        subject: "Your Find teacher training courses account has been deleted",
        body: include(
          "# Your Find teacher training courses account has been deleted.",
          "* your saved courses",
          "Your GOV.UK One Login account has not been deleted.",
        ),
      )
    end
  end

  describe "#inactivity_warning" do
    let(:candidate) { build(:candidate, email_address: "inactive@example.com") }
    let(:mail) { described_class.inactivity_warning(candidate) }

    it "asks the candidate to sign in to keep their account" do
      expect(mail.govuk_notify_template).to eq(Settings.govuk_notify.candidate_inactivity_warning_template_id)
      expect(mail.to).to eq(["inactive@example.com"])
      expect(mail.govuk_notify_personalisation).to include(
        subject: "Log in to keep your Find teacher training account",
        body: include(
          "You have not logged in to your Find teacher training courses account for 3 years.",
          "[Sign in to keep your account](http://find.localhost/candidate/account)",
          "If you do not log in within 4 weeks, we will automatically delete your account.",
        ),
      )
    end
  end
end
