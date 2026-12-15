# frozen_string_literal: true

class CandidateInactivityJob < ApplicationJob
  queue_as :low_priority
  without_auto_retry

  def perform
    return unless FeatureFlag.active?(:candidate_inactivity_deletion) && FeatureFlag.active?(:candidate_accounts)

    Candidate.due_inactivity_deletion.ids.each { |id| delete_if_still_due(id) }
    Candidate.due_inactivity_warning.ids.each { |id| CandidateInactivityWarningJob.perform_later(id) }
  end

private

  def delete_if_still_due(id)
    email_address = nil

    deleted = Candidate.transaction do
      candidate = Candidate.due_inactivity_deletion.lock.find_by(id:)
      next false unless candidate

      email_address = candidate.email_address
      Candidates::DeleteService.call(candidate:, retention: true)
    end

    CandidateMailer.account_deleted(email_address).deliver_later if deleted
  rescue StandardError => e
    Rails.error.report(e, context: { candidate_id: id })
  end
end
