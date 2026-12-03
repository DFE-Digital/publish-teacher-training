# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Publish users edit check", type: :request do
  include DfESignInUserHelper

  let(:provider) { create(:provider) }
  let(:user) { create(:user, providers: [provider]) }
  let(:colleague) { create(:user, providers: [provider]) }
  let(:outsider) { create(:user, email: "outsider@example.com", providers: [create(:provider)]) }

  before { login_user(user) }

  it "does not show a user outside the provider" do
    get publish_provider_recruitment_cycle_user_edit_check_path(provider.provider_code, provider.recruitment_cycle_year, outsider.id)

    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include("outsider@example.com")
  end

  it "does not attach a user outside the provider" do
    put publish_provider_recruitment_cycle_user_edit_check_path(provider.provider_code, provider.recruitment_cycle_year, outsider.id)

    expect(response).to have_http_status(:not_found)
    expect(provider.users.reload).not_to include(outsider)
  end

  it "updates a user in the provider" do
    Publish::UserForm.new(
      user,
      colleague,
      params: { first_name: "Ada", last_name: "Lovelace", email: "changed@example.com" },
    ).stash

    put publish_provider_recruitment_cycle_user_edit_check_path(provider.provider_code, provider.recruitment_cycle_year, colleague.id)

    expect(response).to redirect_to(publish_provider_recruitment_cycle_user_path(provider.provider_code, provider.recruitment_cycle_year, colleague.id))
    expect(colleague.reload.email).to eq("changed@example.com")
  end
end
