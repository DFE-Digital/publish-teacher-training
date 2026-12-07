# frozen_string_literal: true

class DeleteOrphanedCandidateAudits < ActiveRecord::Migration[8.1]
  def up
    Audited.audit_class
      .where(auditable_type: "Candidate")
      .where.not(auditable_id: Candidate.select(:id))
      .delete_all
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
