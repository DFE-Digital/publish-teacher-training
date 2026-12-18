# frozen_string_literal: true

require "rails_helper"

RSpec.describe CandidateInactivityJob do
  it_behaves_like "a Solid Queue job", queue: "low_priority"

  describe "#perform" do
    before do
      FeatureFlag.activate(:candidate_accounts)
      FeatureFlag.activate(:candidate_inactivity_deletion)
    end

    it "enqueues a warning for candidates who last signed in 3 years ago" do
      due = create(:candidate, email_address: "due@example.com", last_signed_in_at: 3.years.ago)
      create(:candidate, email_address: "recent@example.com", last_signed_in_at: 3.years.ago + 1.day)

      expect { described_class.new.perform }
        .to have_enqueued_job(CandidateInactivityWarningJob).with(due.id).exactly(:once)
        .and(have_enqueued_job(CandidateInactivityWarningJob).exactly(:once))
    end

    it "warns a candidate with no recorded sign-in who joined 3 years ago" do
      due = create(:candidate, email_address: "due@example.com", created_at: 3.years.ago)
      create(:candidate, email_address: "recent@example.com", created_at: 3.years.ago + 1.day)

      expect { described_class.new.perform }
        .to have_enqueued_job(CandidateInactivityWarningJob).with(due.id).exactly(:once)
        .and(have_enqueued_job(CandidateInactivityWarningJob).exactly(:once))
    end

    it "does not warn a candidate twice" do
      create(:candidate, last_signed_in_at: 4.years.ago, inactivity_email_sent_at: 1.week.ago)

      expect { described_class.new.perform }.not_to have_enqueued_job(CandidateInactivityWarningJob)
    end

    it "deletes candidates warned 4 weeks ago, records the deletion and confirms it" do
      warned = create(:candidate, email_address: "warned@example.com", last_signed_in_at: 3.years.ago - 4.weeks, inactivity_email_sent_at: 4.weeks.ago)
      kept = create(:candidate, email_address: "kept@example.com", last_signed_in_at: 3.years.ago - 4.weeks, inactivity_email_sent_at: 4.weeks.ago + 1.day)

      expect { described_class.new.perform }
        .to have_enqueued_mail(CandidateMailer, :account_deleted).with("warned@example.com").exactly(:once)

      expect(Candidate.all).to contain_exactly(kept)
      expect(DeletedEntity.sole).to have_attributes(entity_name: "candidate", entity_id: warned.id)
    end

    it "reports a deletion that fails and carries on with the rest" do
      failing = create(:candidate, email_address: "failing@example.com", inactivity_email_sent_at: 5.weeks.ago)
      create(:candidate, email_address: "warned@example.com", inactivity_email_sent_at: 5.weeks.ago)
      due = create(:candidate, email_address: "due@example.com", last_signed_in_at: 4.years.ago)
      error = ActiveRecord::StatementInvalid.new("boom")
      allow(Candidates::DeleteService).to receive(:call).and_call_original
      allow(Candidates::DeleteService).to receive(:call).with(candidate: failing, retention: true).and_raise(error)
      allow(Rails.error).to receive(:report)

      expect { described_class.new.perform }
        .to have_enqueued_mail(CandidateMailer, :account_deleted).with("warned@example.com").exactly(:once)
        .and(have_enqueued_job(CandidateInactivityWarningJob).with(due.id))

      expect(Rails.error).to have_received(:report).with(error, context: { candidate_id: failing.id })
      expect(Candidate.all).to contain_exactly(failing, due)
    end

    it "does nothing with the flag off" do
      FeatureFlag.deactivate(:candidate_inactivity_deletion)
      create(:candidate, email_address: "due@example.com", last_signed_in_at: 4.years.ago)
      create(:candidate, email_address: "warned@example.com", last_signed_in_at: 4.years.ago, inactivity_email_sent_at: 5.weeks.ago)

      expect { described_class.new.perform }.not_to have_enqueued_job

      expect(Candidate.count).to eq(2)
    end

    it "does nothing with candidate accounts off, because nobody could sign in to keep theirs" do
      FeatureFlag.deactivate(:candidate_accounts)
      create(:candidate, email_address: "due@example.com", last_signed_in_at: 4.years.ago)
      create(:candidate, email_address: "warned@example.com", last_signed_in_at: 4.years.ago, inactivity_email_sent_at: 5.weeks.ago)

      expect { described_class.new.perform }.not_to have_enqueued_job

      expect(Candidate.count).to eq(2)
    end
  end
end
