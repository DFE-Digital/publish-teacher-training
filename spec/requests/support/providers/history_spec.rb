# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Support provider history" do
  include DfESignInUserHelper

  let(:admin) { create(:user, :admin) }
  let(:provider) { create(:provider, provider_name: "2Schools Consortium", provider_code: "T92") }

  before do
    host! URI(Settings.base_url).host
    login_user(admin)
  end

  def history_path(**params)
    support_recruitment_cycle_provider_history_index_path(provider.recruitment_cycle_year, provider, **params)
  end

  def create_changes(count)
    count.times do |index|
      number = count - index
      Audited::Audit.create!(
        auditable: provider,
        user: admin,
        action: "update",
        audited_changes: { "provider_name" => ["2Schools Consortium", sprintf("Change %02d", number)] },
        version: index + 1,
        created_at: index.minutes.ago,
      )
    end
  end

  it "lists 20 changes on one page" do
    create_changes(20)

    get history_path

    expect(response.body).to include("Change 20")
    expect(response.body).to include("Change 01")
    expect(response.body).not_to include("govuk-pagination")
  end

  it "paginates once there are more than 20 changes" do
    create_changes(21)

    get history_path

    expect(response.body).to include("Change 21")
    expect(response.body).to include("Change 02")
    expect(response.body).not_to include("Change 01")
    expect(response.body).to include("govuk-pagination")

    get history_path(page: 2)

    expect(response.body).to include("Change 01")
    expect(response.body).not_to include("Change 21")
  end
end
