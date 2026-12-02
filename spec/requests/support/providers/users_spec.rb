# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Support provider users" do
  include DfESignInUserHelper

  let(:provider) { create(:provider) }
  let(:admin) { create(:user, :admin) }

  before do
    host! URI(Settings.base_url).host
    login_user(admin)
  end

  describe "GET /support/:year/providers/:id/users" do
    it "sorts by name and does not show the Publish managing users callout" do
      create(:user, first_name: "Anon", last_name: "Anon", providers: [provider])
      create(:user, first_name: "Abigal", last_name: "Governor", providers: [provider])

      get support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("<strong>Name A to Z</strong>")
      expect(response.body).to include("Most recently signed in")
      expect(response.body).not_to include("Managing users")
      expect(user_names).to eq(["Abigal Governor", "Anon Anon"])
    end

    it "links add user in Publish with a return to support" do
      get support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider)

      expect(response.body).to include("Add user in Publish")
      expect(response.body).to include("return_to=support")
      expect(response.body).to include("support_return%5Brecruitment_cycle_year%5D=#{provider.recruitment_cycle_year}")
    end

    it "keeps page and sort on the add user in Publish link" do
      create_list(:user, 21, providers: [provider])

      get support_recruitment_cycle_provider_users_path(
        provider.recruitment_cycle_year,
        provider,
        page: 2,
        sort: "last_signed_in",
      )

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("support_return%5Brecruitment_cycle_year%5D=#{provider.recruitment_cycle_year}")
      expect(response.body).to include("support_return%5Bpage%5D=2")
      expect(response.body).to include("support_return%5Bsort%5D=last_signed_in")
    end

    it "links remove user in Publish with a return to support" do
      provider_user = create(:user, providers: [provider])

      get support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider)

      expect(response.body).to include("Remove user in Publish")
      expect(response.body).to include("/publish/organisations/#{provider.provider_code}/users/#{provider_user.id}/delete?")
      expect(response.body).to include("return_to=support")
      expect(response.body).not_to include("back_to=")
      expect(response.body).to include("support_return%5Brecruitment_cycle_year%5D=#{provider.recruitment_cycle_year}")
    end

    it "sorts by most recently signed in, with people who have never signed in last" do
      recent = create(:user, first_name: "Recent", last_name: "Person", providers: [provider], last_login_date_utc: 1.hour.ago)
      never = create(:user, first_name: "Never", last_name: "Signed", providers: [provider], last_login_date_utc: nil)

      get support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider, sort: "last_signed_in")

      expect(response.body).to include("<strong>Most recently signed in</strong>")
      expect(user_names).to eq([recent.full_name, never.full_name])
    end

    it "shows 20 users on the first page" do
      create_list(:user, 21, providers: [provider])

      get support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider)

      expect(response.body.scan('class="govuk-table__row user-row"').size).to eq(20)
    end

    it "redirects an overflow page to the last page" do
      create_list(:user, 20, providers: [provider])

      get support_recruitment_cycle_provider_users_path(
        provider.recruitment_cycle_year,
        provider,
        page: 2,
        sort: "last_signed_in",
      )

      expect(response).to redirect_to(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
          sort: "last_signed_in",
        ),
      )
    end
  end

  def user_names
    Nokogiri::HTML(response.body).css(".user-row .govuk-heading-s").map { |link| link.text.strip }
  end
end
