# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261207144107_delete_orphaned_candidate_audits")

describe DeleteOrphanedCandidateAudits do
  it "deletes audits whose candidate is gone and keeps every other audit" do
    deleted_candidate = create(:candidate)
    deleted_candidate.destroy!
    kept_candidate = create(:candidate, email_address: "kept@example.com")
    kept_user = create(:user, id: deleted_candidate.id)

    described_class.new.up

    expect(Audited.audit_class.pluck(:auditable_type, :auditable_id))
      .to contain_exactly(["Candidate", kept_candidate.id], ["User", kept_user.id])
  end
end
