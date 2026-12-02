# frozen_string_literal: true

class CandidateMailerPreview < ActionMailer::Preview
  def account_deleted
    CandidateMailer.account_deleted("preview@example.com")
  end
end
