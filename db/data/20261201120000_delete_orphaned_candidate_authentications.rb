# frozen_string_literal: true

class DeleteOrphanedCandidateAuthentications < ActiveRecord::Migration[8.1]
  def up
    Authentication
      .where(authenticable_type: "Candidate")
      .where.not(authenticable_id: Candidate.select(:id))
      .delete_all
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
