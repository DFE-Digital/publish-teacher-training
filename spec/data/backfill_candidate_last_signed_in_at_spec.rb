# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261214161246_backfill_candidate_last_signed_in_at")

describe BackfillCandidateLastSignedInAt do
  around { |example| freeze_time { example.run } }

  def candidate_created(ago, email_address)
    create(:candidate, email_address:, created_at: ago.ago)
  end

  it "sets each candidate's last sign-in to their latest activity, keeping a later recorded sign-in" do
    with_session = candidate_created(5.years, "session@example.com")
    create(:session, sessionable: with_session, session_key: "live").update_columns(created_at: 3.years.ago, updated_at: 2.years.ago)

    signed_out = candidate_created(5.years, "signed-out@example.com")
    create(:session, sessionable: signed_out, session_key: "gone").destroy!
    Audited.audit_class.where(auditable_type: "Session").update_all(created_at: 3.years.ago)
    Audited.audit_class.where(auditable_type: "Session", action: "destroy").update_all(created_at: 1.year.ago)

    with_note = candidate_created(5.years, "note@example.com")
    create(:saved_course, candidate: with_note).update_columns(updated_at: 6.months.ago)

    with_search = candidate_created(5.years, "search@example.com")
    create(:recent_search, find_candidate: with_search).update_columns(updated_at: 3.months.ago)

    with_alert = candidate_created(5.years, "alert@example.com")
    create(:email_alert, candidate: with_alert, created_at: 2.months.ago).update_columns(updated_at: 1.day.ago)

    idle = candidate_created(4.years, "idle@example.com")
    create(:session, sessionable: create(:user, id: idle.id), session_key: "user").touch

    recorded = candidate_created(5.years, "recorded@example.com")
    recorded.update_columns(last_signed_in_at: 1.week.ago)
    create(:recent_search, find_candidate: recorded).update_columns(updated_at: 1.month.ago)

    described_class.new.up

    expect(Candidate.order(:id).pluck(:email_address, :last_signed_in_at)).to eq(
      [
        ["session@example.com", 2.years.ago],
        ["signed-out@example.com", 1.year.ago],
        ["note@example.com", 6.months.ago],
        ["search@example.com", 3.months.ago],
        ["alert@example.com", 2.months.ago],
        ["idle@example.com", 4.years.ago],
        ["recorded@example.com", 1.week.ago],
      ],
    )
  end

  it "skips a session audit whose candidate id is not a plain number instead of failing" do
    candidate = candidate_created(4.years, "candidate@example.com")
    Audited.audit_class.create!(
      auditable_type: "Session", auditable_id: 1, action: "update",
      audited_changes: { "sessionable_type" => "Candidate", "sessionable_id" => [candidate.id, candidate.id + 1] }
    )

    described_class.new.up

    expect(candidate.reload.last_signed_in_at).to eq(4.years.ago)
  end
end
