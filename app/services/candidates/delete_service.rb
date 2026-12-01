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
        candidate.lock!
        deleted_records = removed_rows.transform_values(&:ids).compact_blank if retention

        removed_rows.fetch(Audited.audit_class.table_name).delete_all
        candidate.without_auditing { candidate.destroy! }

        DeletedEntity.create!(entity_name: Candidate.table_name, entity_id: candidate.id, deleted_records:) if retention
      end
    rescue ActiveRecord::RecordNotFound
      nil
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
        Audited.audit_class.table_name => Audited.audit_class.where(auditable: candidate),
      }
    end
  end
end
