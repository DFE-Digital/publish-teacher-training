# frozen_string_literal: true

class ProviderHistoryZendeskTicket < ApplicationRecord
  ZENDESK_TICKET_URL = "https://becomingateacher.zendesk.com/agent/tickets/%<number>s"
  TICKET_NUMBER_FORMAT = /\A\d+\z/

  belongs_to :audit, class_name: "Audited::Audit"

  normalizes :ticket_number, with: ->(ticket_number) { ticket_number.to_s.strip }

  validates :change_type, presence: true
  validates :ticket_number, presence: true
  validates :ticket_number, format: { with: TICKET_NUMBER_FORMAT }, allow_blank: true

  def url
    sprintf(ZENDESK_TICKET_URL, number: ticket_number)
  end
end
