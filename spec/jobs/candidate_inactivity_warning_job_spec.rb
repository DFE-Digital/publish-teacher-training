# frozen_string_literal: true

require "rails_helper"

RSpec.describe CandidateInactivityWarningJob do
  it_behaves_like "a Solid Queue job", queue: "mailers"

  describe "#perform" do
    let(:mail) { double(deliver_now: true) }

    before { allow(CandidateMailer).to receive(:inactivity_warning).and_return(mail) }

    it "sends the warning and records when it was sent" do
      freeze_time do
        candidate = create(:candidate, last_signed_in_at: 3.years.ago)

        described_class.perform_now(candidate.id)

        expect(CandidateMailer).to have_received(:inactivity_warning).with(candidate)
        expect(mail).to have_received(:deliver_now)
        expect(candidate.reload.inactivity_email_sent_at).to eq(Time.current)
      end
    end

    it "skips a candidate who signed in after the warning was enqueued" do
      candidate = create(:candidate, last_signed_in_at: 1.minute.ago)

      described_class.perform_now(candidate.id)

      expect(CandidateMailer).not_to have_received(:inactivity_warning)
      expect(candidate.reload.inactivity_email_sent_at).to be_nil
    end

    it "skips a candidate already warned" do
      candidate = create(:candidate, last_signed_in_at: 3.years.ago, inactivity_email_sent_at: 1.day.ago)

      expect { described_class.perform_now(candidate.id) }.not_to(change { candidate.reload.inactivity_email_sent_at })
      expect(CandidateMailer).not_to have_received(:inactivity_warning)
    end

    it "is discarded when the candidate has been deleted" do
      expect { described_class.perform_now(0) }.not_to raise_error
    end
  end
end
