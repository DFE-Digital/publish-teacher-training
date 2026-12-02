# frozen_string_literal: true

class DeleteOrphanedCandidateSessionAudits < ActiveRecord::Migration[8.1]
  def up
    Audited.audit_class
      .where(auditable_type: "Session")
      .where("audited_changes ->> 'sessionable_type' = 'Candidate'")
      .where.not("audited_changes ->> 'sessionable_id' IN (?)", Candidate.select("id::text"))
      .delete_all
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
