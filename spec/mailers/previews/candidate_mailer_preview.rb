# frozen_string_literal: true

class CandidateMailerPreview < ActionMailer::Preview
  def account_deleted
    CandidateMailer.account_deleted("preview@example.com")
  end

  def inactivity_warning
    CandidateMailer.inactivity_warning(Candidate.new(email_address: "preview@example.com"))
  end
end
