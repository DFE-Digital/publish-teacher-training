# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Support editing a provider code" do
  include DfESignInUserHelper

  let(:provider) { create(:provider, provider_code: "Q10") }
  let(:admin) { create(:user, :admin) }

  before do
    host! URI(Settings.base_url).host
    login_user(admin)
  end

  describe "GET edit" do
    it "shows an editable provider code when no course has been published" do
      create(:course, provider:)

      get edit_support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('name="provider[provider_code]"')
      expect(response.body).to include("We’ll check that the provider code is valid and is not already in use on Publish for this recruitment cycle")
      expect(response.body).not_to include("The provider code cannot be changed")
    end

    it "shows the provider code as text when a course has been published" do
      create(:course, :published, provider:)

      get edit_support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider)

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('name="provider[provider_code]"')
      expect(response.body).to include("The provider code cannot be changed because the provider has one or more published courses")
      expect(response.body).not_to include("We’ll check that the provider code is valid")
      expect(response.body).to include(provider.provider_code)
    end

    it "shows an editable provider code when a training partner's published course is ratified by someone else" do
      accredited_provider = create(:accredited_provider, recruitment_cycle: provider.recruitment_cycle)
      training_provider = create(:provider, recruitment_cycle: accredited_provider.recruitment_cycle)
      create(:provider_partnership, accredited_provider:, training_provider:)
      create(:course, :published, :with_accrediting_provider, provider: training_provider)

      get edit_support_recruitment_cycle_provider_path(accredited_provider.recruitment_cycle_year, accredited_provider)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('name="provider[provider_code]"')
      expect(response.body).not_to include("The provider code cannot be changed")
    end

    it "shows the provider code as text when the provider is ratifying a course run by a training partner" do
      accredited_provider = create(:accredited_provider, recruitment_cycle: provider.recruitment_cycle)
      training_provider = create(:provider, recruitment_cycle: accredited_provider.recruitment_cycle)
      create(:provider_partnership, accredited_provider:, training_provider:)
      create(:course, provider: training_provider, accredited_provider_code: accredited_provider.provider_code)

      get edit_support_recruitment_cycle_provider_path(accredited_provider.recruitment_cycle_year, accredited_provider)

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('name="provider[provider_code]"')
      expect(response.body).to include("The provider code cannot be changed because the provider is ratifying a course run by a training partner")
      expect(response.body).to include(accredited_provider.provider_code)
    end

    it "shows the provider code as text when a published course has been withdrawn" do
      create(:course, :withdrawn, provider:)

      get edit_support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider)

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('name="provider[provider_code]"')
    end
  end

  describe "PATCH update" do
    it "shows the saved provider code in the heading when the new code is already taken" do
      create(:provider, recruitment_cycle: provider.recruitment_cycle, provider_code: "Z99")

      patch support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider), params: {
        provider: { provider_code: "Z99", provider_name: provider.provider_name },
      }

      expect(response.body).to include("#{provider.provider_name} (Q10)")
      expect(response.body).not_to include("#{provider.provider_name} (Z99)")
      expect(response.body).to include('value="Z99"')
    end

    it "shows the saved provider code when a locked provider is sent a new code" do
      create(:course, :published, provider:)

      patch support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider), params: {
        provider: { provider_code: "Z99", provider_name: provider.provider_name },
      }

      expect(response.body).to include("#{provider.provider_name} (Q10)")
      expect(response.body).not_to include("Z99")
    end

    it "does not change the provider code when a course has been withdrawn" do
      create(:course, :withdrawn, provider:)

      patch support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider), params: {
        provider: { provider_code: "Z99", provider_name: provider.provider_name },
      }

      expect(provider.reload.provider_code).to eq("Q10")
      expect(response.body).to include("Provider code cannot be changed because this provider has had a published course")
    end

    it "still updates other details when a course has been published" do
      create(:course, :published, provider:)

      patch support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider), params: {
        provider: { provider_name: "Updated provider name" },
      }

      expect(response).to redirect_to(support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider))
      expect(provider.reload.provider_name).to eq("Updated provider name")
      expect(provider.provider_code).to eq("Q10")
    end
  end
end
