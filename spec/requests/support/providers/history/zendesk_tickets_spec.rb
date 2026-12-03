# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Support provider history Zendesk tickets" do
  include DfESignInUserHelper

  let(:admin) { create(:user, :admin) }
  let(:provider) { create(:provider, provider_name: "2Schools Consortium", provider_code: "T92") }
  let(:audit) { create_audit(provider) }

  before { host! URI(Settings.base_url).host }

  def create_audit(auditable)
    Audited::Audit.create!(
      auditable:,
      user: admin,
      action: "update",
      audited_changes: { "provider_name" => ["2Schools Consortium", "3Schools Consortium"] },
      version: 1,
    )
  end

  def history_path
    support_recruitment_cycle_provider_history_index_path(provider.recruitment_cycle_year, provider)
  end

  def ticket_params(ticket_number)
    { provider_history_zendesk_ticket: { ticket_number: } }
  end

  it "adds a ticket from the history table and then updates it" do
    login_user(admin)
    audit

    get history_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Zendesk")
    add_ticket = response.parsed_body.at_css(".app-table--history__zendesk a")
    expect(add_ticket.text.squish).to eq("Add Zendesk ticket Provider name changed from 2Schools Consortium to 3Schools Consortium")

    get add_ticket[:href]

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("2Schools Consortium (T92)")
    expect(response.body).to include("Add Zendesk ticket")

    post add_ticket[:href].sub("/new", ""), params: ticket_params("694075")

    expect(response).to redirect_to(history_path)
    follow_redirect!
    expect(response.body).to include("Zendesk ticket added")
    view_ticket = response.parsed_body.at_css(".app-table--history__zendesk a")
    expect(view_ticket.text.strip).to eq("View ticket #694075")
    expect(view_ticket[:href]).to eq("https://becomingateacher.zendesk.com/agent/tickets/694075")

    change_ticket = response.parsed_body.css(".app-table--history__zendesk a").last
    expect(change_ticket.text.strip).to eq("Change Zendesk ticket")

    get change_ticket[:href]

    expect(response.body).to include("Update Zendesk ticket")
    expect(response.parsed_body.at_css("input[name='provider_history_zendesk_ticket[ticket_number]']")[:value]).to eq("694075")

    patch change_ticket[:href].sub("/edit", ""), params: ticket_params("864346")

    expect(response).to redirect_to(history_path)
    follow_redirect!
    expect(response.body).to include("Zendesk ticket updated")
    expect(response.body).to include("View ticket #864346")
    expect(response.body).to include("https://becomingateacher.zendesk.com/agent/tickets/864346")
  end

  it "shows an error when a ticket for that change was just added" do
    login_user(admin)
    ProviderHistoryZendeskTicket.create!(audit:, change_type: "provider_name", ticket_number: "694075")
    duplicate = ProviderHistoryZendeskTicket.new(audit:, change_type: "provider_name")
    allow(ProviderHistoryZendeskTicket).to receive(:find_or_initialize_by).and_return(duplicate)

    post support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name"),
         params: ticket_params("864346")

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("A Zendesk ticket has already been added for this change")
    expect(response.parsed_body.at_css("input[name='provider_history_zendesk_ticket[ticket_number]']")[:value]).to eq("864346")
    expect(ProviderHistoryZendeskTicket.find_by!(audit:, change_type: "provider_name").ticket_number).to eq("694075")
  end

  it "asks for a numeric ticket number" do
    login_user(admin)

    post support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name"),
         params: ticket_params("")

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Enter a Zendesk ticket number")

    post support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name"),
         params: ticket_params("not-a-ticket")

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Enter a Zendesk ticket number, like 694075")
  end

  it "returns not found when the change type does not belong to the audit" do
    login_user(admin)

    get new_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_code")

    expect(response).to have_http_status(:not_found)
  end

  it "redirects new to edit when the change already has a ticket" do
    login_user(admin)
    ProviderHistoryZendeskTicket.create!(audit:, change_type: "provider_name", ticket_number: "694075")

    get new_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name")

    expect(response).to redirect_to(
      edit_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name"),
    )
  end

  it "redirects edit to new when the change has no ticket" do
    login_user(admin)

    get edit_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name")

    expect(response).to redirect_to(
      new_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name"),
    )
  end

  it "does not attach a ticket to another provider's history" do
    login_user(admin)
    other_provider = create(:provider)
    other_audit = create_audit(other_provider)

    get new_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, other_audit, change_type: "provider_name")

    expect(response).to have_http_status(:not_found)
  end

  it "does not let a provider user add a ticket" do
    login_user(create(:user, providers: [provider]))

    get new_support_recruitment_cycle_provider_history_zendesk_ticket_path(provider.recruitment_cycle_year, provider, audit, change_type: "provider_name")

    expect(response).to have_http_status(:forbidden)
  end
end
