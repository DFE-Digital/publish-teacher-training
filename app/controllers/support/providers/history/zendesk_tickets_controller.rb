# frozen_string_literal: true

module Support
  module Providers
    module History
      class ZendeskTicketsController < ApplicationController
        before_action :zendesk_ticket
        before_action :redirect_when_ticket_state_does_not_match_page, only: %i[new edit]

        def new; end

        def create
          save_ticket(:new, ".added")
        end

        def edit; end

        def update
          save_ticket(:edit, ".updated")
        end

      private

        def save_ticket(template, notice_key)
          if zendesk_ticket.update(ticket_number: ticket_number_param)
            redirect_to history_path, flash: { success: t(notice_key) }
          else
            render template, status: :unprocessable_content
          end
        end

        def provider
          @provider ||= recruitment_cycle.providers.find(params[:provider_id])
        end

        def audit
          @audit ||= HistoryQuery.for(provider).audits_scope.find(params[:history_id])
        end

        def zendesk_ticket
          @zendesk_ticket ||= ProviderHistoryZendeskTicket.find_or_initialize_by(audit:, change_type: verified_change_type)
        end

        def verified_change_type
          type = requested_change_type
          entry = HistoryQuery.for(provider).entries_for([audit]).find { |item| item.change_type.to_s == type }
          raise ActiveRecord::RecordNotFound if entry.nil?

          type
        end

        def requested_change_type
          params[:change_type].presence || params.dig(:provider_history_zendesk_ticket, :change_type).to_s.presence
        end

        def ticket_number_param
          params.expect(provider_history_zendesk_ticket: [:ticket_number])[:ticket_number]
        end

        def history_path
          support_recruitment_cycle_provider_history_index_path(provider.recruitment_cycle_year, provider)
        end

        def redirect_when_ticket_state_does_not_match_page
          if action_name == "new" && zendesk_ticket.persisted?
            redirect_to edit_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: zendesk_ticket.change_type)
          elsif action_name == "edit" && zendesk_ticket.new_record?
            redirect_to new_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: zendesk_ticket.change_type)
          end
        end
      end
    end
  end
end
