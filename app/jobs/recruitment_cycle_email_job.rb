# frozen_string_literal: true

# Sends one automated recruitment cycle email to one user.
#
# A RecruitmentCycleEmail row is saved before the Notify call, and sent_at is
# set after it. The unique index makes the row a claim, so two runs cannot
# both send. The email is built before the claim, so a mailer error leaves no
# claim. Errors where Notify did not send the email remove the claim: the
# request did not reach Notify, or Notify refused it with a 4xx response. A
# connection error or rate limit retries, and the daily job enqueues the
# email again after any other 4xx. Any other error keeps the claim, because
# Notify may have sent the email. To send again after one of those, delete
# the row with no sent_at and retry the job.
class RecruitmentCycleEmailJob < ApplicationJob
  queue_as :mailers
  # A daily run can enqueue thousands of these. Solid Queue picks smaller
  # numbers first within a queue (default 0), so sign-in emails and other
  # mail on this queue do not wait behind them.
  queue_with_priority 10

  CONNECTION_ERRORS = [Net::OpenTimeout, SocketError, Errno::ECONNREFUSED].freeze
  # ClientError covers every 4xx response, RateLimitError included.
  NOT_SENT_ERRORS = [*CONNECTION_ERRORS, Notifications::Client::ClientError].freeze

  retry_on(*CONNECTION_ERRORS, attempts: 3, wait: :polynomially_longer)
  # Notify's limit is per minute, so back off long enough for the window to reset.
  retry_on Notifications::Client::RateLimitError, attempts: 5, wait: 1.minute
  fail_without_retry_on Notifications::Client::ServerError, Net::ReadTimeout
  discard_on ActiveRecord::RecordNotFound

  def perform(user_id, recruitment_cycle_id, kind)
    user = User.find(user_id)
    recruitment_cycle = RecruitmentCycle.find(recruitment_cycle_id)
    mail = build_mail(user, recruitment_cycle, kind)
    # A MessageDelivery runs the mailer method only when it is read. Read it
    # here, so that a mailer error happens before the claim.
    mail.message

    claim = claim(user, recruitment_cycle, kind)
    return if claim.nil?

    begin
      mail.deliver_now
    rescue *NOT_SENT_ERRORS
      claim.destroy!
      raise
    end

    claim.update!(sent_at: Time.current)
  end

private

  def claim(user, recruitment_cycle, kind)
    RecruitmentCycleEmail.create!(user:, recruitment_cycle:, kind:)
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  # Each kind has a mailer method of the same name.
  def build_mail(user, recruitment_cycle, kind)
    raise ArgumentError, "Unknown recruitment cycle email kind: #{kind}" unless RecruitmentCycleEmail.kinds.key?(kind)

    Users::RecruitmentCycleMailer.public_send(kind, user:, recruitment_cycle:)
  end
end
