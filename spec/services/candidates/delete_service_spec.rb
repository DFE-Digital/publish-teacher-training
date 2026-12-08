# frozen_string_literal: true

require "rails_helper"

RSpec.describe Candidates::DeleteService do
  let(:candidate) { create(:candidate) }

  def remaining_rows(candidate_id)
    {
      candidate: Candidate.where(id: candidate_id),
      saved_course: SavedCourse.where(candidate_id:),
      session: Session.where(sessionable_type: "Candidate", sessionable_id: candidate_id),
      authentication: Authentication.where(authenticable_type: "Candidate", authenticable_id: candidate_id),
      recent_search: RecentSearch.where(find_candidate_id: candidate_id),
      email_alert: Candidate::EmailAlert.where(candidate_id:),
      audit: Audited.audit_class.where(auditable_type: "Candidate", auditable_id: candidate_id),
    }.transform_values(&:count)
  end

  context "with a candidate holding every kind of personal data" do
    let(:course) { create(:course) }
    let!(:authentication) { create(:authentication, authenticable: candidate) }
    let!(:session) { create(:session, sessionable: candidate) }
    let!(:signed_out_session_id) { create(:session, sessionable: candidate, session_key: "signed-out").tap(&:destroy!).id }
    let!(:saved_course) { create(:saved_course, candidate:, course:, note: "Close to home") }
    let!(:recent_search) { create(:recent_search, find_candidate: candidate) }
    let!(:discarded_recent_search) { create(:recent_search, find_candidate: candidate, discarded_at: Time.current) }
    let!(:email_alert) { create(:email_alert, candidate:) }
    let!(:unsubscribed_email_alert) { create(:email_alert, candidate:, unsubscribed_at: Time.current) }

    def session_audits = Audited.audit_class.where(auditable_type: "Session", auditable_id: [session.id, signed_out_session_id])

    it "removes the candidate and every row of their personal data without writing an audit" do
      expect { described_class.call(candidate:) }
        .to change { remaining_rows(candidate.id) }
        .from(candidate: 1, saved_course: 1, session: 1, authentication: 1, recent_search: 2, email_alert: 2, audit: 1)
        .to(candidate: 0, saved_course: 0, session: 0, authentication: 0, recent_search: 0, email_alert: 0, audit: 0)
        .and change(session_audits, :count).from(3).to(0)
    end

    it "leaves other candidates, their courses and providers, and users sharing the candidate's id untouched" do
      other_candidate = create(:candidate, email_address: "other@example.com")
      create(:authentication, authenticable: other_candidate, subject_key: "other")
      create(:saved_course, candidate: other_candidate, course:, note: "Also saved")
      user = create(:user, id: candidate.id)
      user_session = create(:session, sessionable: user, session_key: "publish-user")

      expect { described_class.call(candidate:) }.not_to(change do
        [remaining_rows(other_candidate.id), course.reload.attributes, course.provider.reload.attributes, user.authentications.reload.to_a, user_session.audits.reload.to_a]
      end)
    end

    it "records nothing for data retention when Support deletes a candidate" do
      expect { described_class.call(candidate:) }.not_to change(DeletedEntity, :count)
    end

    it "records every removed row for data retention" do
      audits = candidate.audits.ids + session_audits.ids

      described_class.call(candidate:, retention: true)

      expect(DeletedEntity.sole).to have_attributes(
        entity_name: "candidate",
        entity_id: candidate.id,
        deleted_records: {
          "candidate" => [candidate.id],
          "saved_course" => [saved_course.id],
          "session" => [session.id],
          "authentication" => [authentication.id],
          "candidate_recent_search" => contain_exactly(recent_search.id, discarded_recent_search.id),
          "candidate_email_alerts" => contain_exactly(email_alert.id, unsubscribed_email_alert.id),
          "audit" => match_array(audits),
        },
      )
    end

    it "leaves the candidate and their data in place when the retention record cannot be written" do
      allow(DeletedEntity).to receive(:create!).and_raise(ActiveRecord::RecordNotFound)

      expect { described_class.call(candidate:, retention: true) }
        .to raise_error(ActiveRecord::RecordNotFound)
        .and(not_change { remaining_rows(candidate.id) })
    end
  end

  it "records only the tables that held rows" do
    described_class.call(candidate:, retention: true)

    expect(DeletedEntity.sole.deleted_records.keys).to contain_exactly("candidate", "audit")
  end

  it "treats deleting an already deleted candidate as done, without recording it twice" do
    stale_candidate = Candidate.find(candidate.id)
    described_class.call(candidate:, retention: true)

    expect { described_class.call(candidate: stale_candidate, retention: true) }.not_to change(DeletedEntity, :count)
  end

  it "reports whether this call deleted the candidate" do
    stale_candidate = Candidate.find(candidate.id)

    expect(described_class.call(candidate:)).to be(true)
    expect(described_class.call(candidate: stale_candidate)).to be(false)
  end

  it "removes and records sessions written after the caller loaded the candidate's sessions" do
    loaded_session = create(:session, sessionable: candidate)
    preloaded_candidate = Candidate.includes(:sessions).find(candidate.id)
    later_session = create(:session, sessionable: candidate, session_key: "later")

    described_class.call(candidate: preloaded_candidate, retention: true)

    expect(Session.where(id: [loaded_session.id, later_session.id])).to be_empty
    expect(DeletedEntity.sole.deleted_records["session"]).to contain_exactly(loaded_session.id, later_session.id)
  end

  describe "racing a sign-in", :commits_data, :no_default_recycle do
    self.use_transactional_tests = false

    let!(:candidate) { create(:candidate) }

    after do
      Session.where(sessionable_type: "Candidate", sessionable_id: candidate.id).delete_all
      Candidate.where(id: candidate.id).delete_all
      Audited.audit_class.where(auditable_type: "Candidate", auditable_id: candidate.id).delete_all
      Audited.audit_class.where(auditable_type: "Session").where("audited_changes ->> 'sessionable_id' = ?", candidate.id.to_s).delete_all
    end

    it "waits for a sign-in holding the candidate and removes the session it wrote" do
      sign_in_locked = Concurrent::Event.new

      sign_in = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Candidate.transaction do
            Candidate.lock_for_sign_in(candidate.id)
            sign_in_locked.set
            sleep 0.2
            create(:session, sessionable: candidate)
          end
        end
      end

      expect(sign_in_locked.wait(10)).to be(true)
      described_class.call(candidate:)
      sign_in.value

      expect(remaining_rows(candidate.id).values).to all(be_zero)
    end
  end
end
