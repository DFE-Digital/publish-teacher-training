# frozen_string_literal: true

module Candidates
  class DeleteService
    include ServicePattern

    def initialize(candidate:, retention: false)
      @candidate = candidate
      @retention = retention
    end

    def call
      Candidate.transaction do
        @candidate = Candidate.lock.find_by(id: candidate.id)
        next false unless candidate

        deleted_records = removed_rows.transform_values(&:ids).compact_blank if retention

        removed_rows.fetch(Audited.audit_class.table_name).delete_all
        Session.without_auditing { candidate.without_auditing { candidate.destroy! } }

        DeletedEntity.create!(entity_name: Candidate.table_name, entity_id: candidate.id, deleted_records:) if retention
        true
      end
    end

  private

    attr_reader :candidate, :retention

    def removed_rows
      {
        Candidate.table_name => Candidate.where(id: candidate.id),
        SavedCourse.table_name => candidate.saved_courses,
        Session.table_name => candidate.sessions,
        Authentication.table_name => candidate.authentications,
        RecentSearch.table_name => candidate.recent_searches,
        Candidate::EmailAlert.table_name => candidate.email_alerts,
        Audited.audit_class.table_name => audits,
      }
    end

    def audits
      Audited.audit_class.where(auditable: candidate).or(
        Audited.audit_class
          .where(auditable_type: Session.name)
          .where("audited_changes ->> 'sessionable_type' = ? AND audited_changes ->> 'sessionable_id' = ?", Candidate.name, candidate.id.to_s),
      )
    end
  end
end
