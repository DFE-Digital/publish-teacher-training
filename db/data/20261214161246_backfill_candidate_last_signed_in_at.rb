# frozen_string_literal: true

class BackfillCandidateLastSignedInAt < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    safety_assured do
      execute <<~SQL
        WITH activity AS (
          SELECT sessionable_id::text AS candidate_id, updated_at AS at
          FROM session
          WHERE sessionable_type = 'Candidate'
          UNION ALL
          SELECT audited_changes ->> 'sessionable_id', created_at
          FROM audit
          WHERE auditable_type = 'Session' AND audited_changes ->> 'sessionable_type' = 'Candidate'
          UNION ALL
          SELECT candidate_id::text, updated_at FROM saved_course
          UNION ALL
          SELECT find_candidate_id::text, updated_at FROM candidate_recent_search
          UNION ALL
          SELECT candidate_id::text, created_at FROM candidate_email_alerts
        ),
        latest AS (
          SELECT candidate_id, max(at) AS at FROM activity GROUP BY candidate_id
        )
        UPDATE candidate
        SET last_signed_in_at = GREATEST(candidate.last_signed_in_at, candidate.created_at, latest.at)
        FROM latest
        WHERE latest.candidate_id = candidate.id::text
      SQL

      execute "UPDATE candidate SET last_signed_in_at = created_at WHERE last_signed_in_at IS NULL"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
