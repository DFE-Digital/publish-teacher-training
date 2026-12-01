# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261201120000_delete_orphaned_candidate_authentications")

describe DeleteOrphanedCandidateAuthentications do
  it "deletes authentications whose candidate is gone and keeps every other authentication" do
    deleted_candidate = create(:candidate)
    orphan = create(:authentication, authenticable: deleted_candidate)
    deleted_candidate.delete
    kept_candidate = create(:authentication, authenticable: create(:candidate, email_address: "kept@example.com"))
    kept_user = create(:user, id: deleted_candidate.id).authentications.sole

    described_class.new.up

    expect(Authentication.where(id: [orphan, kept_candidate, kept_user])).to contain_exactly(kept_candidate, kept_user)
  end
end
