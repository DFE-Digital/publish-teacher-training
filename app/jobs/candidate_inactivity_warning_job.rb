# frozen_string_literal: true

class CandidateInactivityWarningJob < ApplicationJob
  queue_as :mailers

  retry_on Net::OpenTimeout, SocketError, Errno::ECONNREFUSED, attempts: 3, wait: :polynomially_longer
  retry_on Notifications::Client::RateLimitError, attempts: 5, wait: 1.minute
  fail_without_retry_on Notifications::Client::ServerError, Net::ReadTimeout, ActiveRecord::Deadlocked
  discard_on ActiveRecord::RecordNotFound

  def perform(candidate_id)
    candidate = Candidate.find(candidate_id)

    candidate.with_lock do
      return unless Candidate.due_inactivity_warning.exists?(candidate.id)

      CandidateMailer.inactivity_warning(candidate).deliver_now
      candidate.update_columns(inactivity_email_sent_at: Time.current)
    end
  end
end
