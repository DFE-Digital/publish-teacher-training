# frozen_string_literal: true

require "rails_helper"

module Find
  describe CandidateAuthenticator do
    let(:oauth) do
      CandidateAuthHelper.mock_auth
    end

    subject { described_class.new(oauth:) }

    describe ".call" do
      context "when no candidate exists yet" do
        it "creates a new Candidate and Authentication" do
          expect { subject.call }.to change(Candidate, :count).by(1).and(change(::Authentication, :count).by(1))
        end
      end

      context "when candidate already exists" do
        before { create(:find_developer_candidate) }

        it "creates a new Candidate and Authentication" do
          expect { subject.call }.to not_change(Candidate, :count).and(not_change(::Authentication, :count))
        end
      end

      context "when a user signs in to Publish with the same subject key" do
        let!(:candidate) { create(:candidate, email_address: "someone.else@example.com") }

        before do
          create(:user, id: candidate.id).authentications.sole.update!(subject_key: "sign_in_user_id")
        end

        it "signs up a new candidate rather than signing in as the candidate sharing the user's id" do
          expect { subject.call }.to change(Candidate, :count).by(1).and(not_change { candidate.reload.email_address })
        end
      end

      context "when candidate email changes" do
        let(:oauth) do
          CandidateAuthHelper.mock_auth(email_address: "different@example.com")
        end

        let!(:candidate) { create(:find_developer_candidate) }

        it "updates the existing Candidate email address" do
          expect { subject.call }.to change { candidate.reload.email_address }.to("different@example.com")
        end

        it "signs in no one and writes no audit when the candidate has been deleted" do
          Candidate.where(id: candidate.id).delete_all

          expect { expect(subject.call).to be_nil }.not_to change(Audited.audit_class, :count)
        end
      end
    end
  end
end
