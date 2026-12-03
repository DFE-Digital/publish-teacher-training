# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::Providers::HistoryQuery do
  subject(:entries) { described_class.call(provider:) }

  let(:provider) { create(:provider, provider_name: "2Schools Consortium", provider_code: "T92") }
  let(:admin) { create(:user, :admin, first_name: "James", last_name: "Turner") }
  let(:provider_user) { create(:user, first_name: "Emily", last_name: "Banks") }
  let(:course) { create(:course, provider:, name: "Primary", course_code: "A123") }

  def create_audit!(auditable:, user:, changes:, created_at: Time.zone.now, action: "update", associated: nil)
    Audited::Audit.create!(
      auditable:,
      user:,
      action:,
      audited_changes: changes,
      version: 1,
      created_at:,
      associated:,
    )
  end

  it "returns provider name changes with admin users tagged" do
    create_audit!(
      auditable: provider,
      user: admin,
      changes: { "provider_name" => ["2Schools Consortium", "3Schools Consortium"] },
      created_at: 2.days.ago,
    )

    entry = entries.find { |item| item.change_type == :provider_name }

    expect(entry.old_value).to eq("2Schools Consortium")
    expect(entry.new_value).to eq("3Schools Consortium")
    expect(entry.change_description).to eq("Provider name changed from 2Schools Consortium to 3Schools Consortium")
    expect(entry.user_name).to eq("James Turner")
    expect(entry).to be_admin
    expect(entry.zendesk_ticket).to be_nil
  end

  it "attaches a zendesk ticket to the matching change" do
    audit = create_audit!(
      auditable: provider,
      user: admin,
      changes: { "provider_name" => ["2Schools Consortium", "3Schools Consortium"] },
    )
    ticket = ProviderHistoryZendeskTicket.create!(audit:, change_type: "provider_name", ticket_number: "694075")

    entry = entries.find { |item| item.change_type == :provider_name }

    expect(entry.audit_id).to eq(audit.id)
    expect(entry.zendesk_ticket).to eq(ticket)
    expect(entry.zendesk_ticket.url).to eq("https://becomingateacher.zendesk.com/agent/tickets/694075")
  end

  it "returns provider code changes" do
    create_audit!(
      auditable: provider,
      user: admin,
      changes: { "provider_code" => %w[1A2 1A3] },
    )

    entry = entries.find { |item| item.change_type == :provider_code }

    expect(entry.old_value).to eq("1A2")
    expect(entry.new_value).to eq("1A3")
  end

  it "returns course name and application status changes with course details" do
    create_audit!(
      auditable: course,
      user: admin,
      changes: { "name" => ["Primary", "Primary with English"] },
      created_at: 3.days.ago,
    )
    create_audit!(
      auditable: course,
      user: provider_user,
      changes: { "application_status" => %w[open closed] },
      created_at: 1.day.ago,
    )

    name_entry = entries.find { |item| item.change_type == :course_name }
    status_entry = entries.find { |item| item.change_type == :application_status }

    expect(name_entry.course).to eq(course)
    expect(name_entry.old_value).to eq("Primary")
    expect(name_entry.new_value).to eq("Primary with English")
    expect(name_entry.change_description).to eq("Primary (A123) Course name changed from Primary to Primary with English")
    expect(name_entry).to be_admin

    expect(status_entry.old_value).to eq("open")
    expect(status_entry.new_value).to eq("closed")
    expect(status_entry.change_description).to eq("Primary (A123) Applications status changed from Open to Closed")
    expect(status_entry.user_name).to eq("Emily Banks")
    expect(status_entry).not_to be_admin
  end

  it "returns enrichment status changes going forward" do
    enrichment = create(:course_enrichment, :published, course:)
    create_audit!(
      auditable: enrichment,
      user: provider_user,
      associated: course,
      changes: { "status" => %w[rolled_over published] },
    )

    entry = entries.find { |item| item.change_type == :enrichment_status }

    expect(entry.old_value).to eq("rolled_over")
    expect(entry.new_value).to eq("published")
    expect(entry.course).to eq(course)
    expect(entry.status_label("rolled_over")).to eq(text: "Rolled over", colour: "yellow")
    expect(entry.status_label("published")).to eq(text: "Published", colour: "teal")
  end

  it "includes enrichment status set on create (for example rollover)" do
    Audited.audit_class.as_user(admin) do
      create(:course_enrichment, :rolled_over, course:)
    end

    entry = entries.find { |item| item.change_type == :enrichment_status && item.old_value.nil? }

    expect(entry).to be_present
    expect(entry.new_value).to eq("rolled_over")
    expect(entry.course).to eq(course)
    expect(entry.change_description).to eq("Primary (A123) Publishing status set to Rolled over")
  end

  it "excludes provider and course create audits from the paginated scope" do
    Audited::Audit.where(auditable: [provider, course]).delete_all

    create_audit!(
      auditable: provider,
      user: admin,
      action: "create",
      changes: { "provider_name" => "2Schools Consortium" },
    )
    create_audit!(
      auditable: course,
      user: admin,
      action: "create",
      changes: { "name" => "Primary" },
    )
    create_audit!(
      auditable: provider,
      user: admin,
      changes: { "provider_name" => %w[Old Newer] },
    )
    create_audit!(
      auditable: course,
      user: admin,
      changes: { "application_status" => %w[closed open] },
    )

    scope = described_class.for(provider).audits_scope

    expect(scope.map(&:action)).to all(eq("update"))
    expect(scope.count).to eq(2)
    expect(entries.map(&:change_type)).to contain_exactly(:provider_name, :application_status)
  end

  it "normalises integer enum values from audited_changes" do
    create_audit!(
      auditable: course,
      user: admin,
      changes: { "application_status" => [0, 1] },
    )

    entry = entries.find { |item| item.change_type == :application_status }

    expect(entry.old_value).to eq("closed")
    expect(entry.new_value).to eq("open")
  end

  it "leaves unknown non-numeric enum strings unchanged" do
    create_audit!(
      auditable: course,
      user: admin,
      changes: { "application_status" => %w[anything weird] },
    )

    entry = entries.find { |item| item.change_type == :application_status }

    expect(entry.old_value).to eq("anything")
    expect(entry.new_value).to eq("weird")
    expect(entry.status_label("anything")).to eq(text: "Anything", colour: "grey")
  end

  it "orders entries reverse chronologically and ignores irrelevant course audits" do
    create_audit!(
      auditable: course,
      user: admin,
      changes: { "changed_at" => [1.day.ago, Time.zone.now] },
      created_at: 1.hour.ago,
    )
    create_audit!(
      auditable: provider,
      user: admin,
      changes: { "provider_name" => %w[Old Newer] },
      created_at: 2.days.ago,
    )
    create_audit!(
      auditable: course,
      user: admin,
      changes: { "application_status" => %w[closed open] },
      created_at: 1.day.ago,
    )

    expect(entries.map(&:change_type)).to eq(%i[application_status provider_name])
  end

  it "falls back to System when there is no user" do
    create_audit!(
      auditable: provider,
      user: nil,
      changes: { "provider_name" => %w[A B] },
    )

    expect(entries.first.user_name).to eq("System")
    expect(entries.first).not_to be_admin
  end

  it "shows Deleted user when the audit user no longer exists" do
    deleted_user = create(:user, first_name: "Gone", last_name: "Person")
    create_audit!(
      auditable: provider,
      user: deleted_user,
      changes: { "provider_name" => %w[A B] },
    )
    deleted_user.destroy!

    expect(entries.first.user_name).to eq("Deleted user")
    expect(entries.first).not_to be_admin
  end

  describe "searching" do
    subject(:searched) do
      described_class.for(provider, search:).call.map { |entry| [entry.change_type, entry.course&.course_code, entry.user_name] }
    end

    let(:other_course) { create(:course, provider:, name: "Mathematics", course_code: "B456") }

    before do
      create_audit!(auditable: provider, user: admin, changes: { "provider_name" => %w[A B] }, created_at: 4.days.ago)
      create_audit!(auditable: course, user: provider_user, changes: { "application_status" => %w[open closed] }, created_at: 3.days.ago)
      create_audit!(
        auditable: create(:course_enrichment, :published, course:),
        associated: course,
        user: admin,
        changes: { "status" => %w[rolled_over published] },
        created_at: 2.days.ago,
      )
      create_audit!(auditable: other_course, user: admin, changes: { "application_status" => %w[closed open] }, created_at: 1.day.ago)
    end

    context "with part of a course name in mixed case" do
      let(:search) { " pRIMa " }

      it "returns the course and enrichment changes for that course" do
        expect(searched).to eq([
          [:enrichment_status, "A123", "System"],
          [:enrichment_status, "A123", "James Turner"],
          [:application_status, "A123", "Emily Banks"],
        ])
      end
    end

    context "with a course code" do
      let(:search) { "b456" }

      it "returns the changes for that course" do
        expect(searched).to eq([[:application_status, "B456", "James Turner"]])
      end
    end

    context "with a user name" do
      let(:search) { "Emily Banks" }

      it "returns the changes that user made" do
        expect(searched).to eq([[:application_status, "A123", "Emily Banks"]])
      end
    end
  end
end
