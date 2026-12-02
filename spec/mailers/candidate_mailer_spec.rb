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
end
