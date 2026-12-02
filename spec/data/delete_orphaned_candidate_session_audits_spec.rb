# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261202150000_delete_orphaned_candidate_session_audits")

describe DeleteOrphanedCandidateSessionAudits do
  it "deletes session audits whose candidate is gone and keeps every other session audit" do
    deleted_candidate = create(:candidate)
    create(:session, sessionable: deleted_candidate, session_key: "deleted").destroy!
    Candidate.where(id: deleted_candidate.id).delete_all
    kept_candidate = create(:candidate, email_address: "kept@example.com")
    kept_session = create(:session, sessionable: kept_candidate, session_key: "kept")
    user_session = create(:session, sessionable: create(:user, id: deleted_candidate.id), session_key: "user")

    described_class.new.up

    expect(Audited.audit_class.where(auditable_type: "Session").pluck(:auditable_id))
      .to contain_exactly(kept_session.id, user_session.id)
  end
end
