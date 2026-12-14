# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Publish provider users", type: :request do
  include DfESignInUserHelper

  let(:provider) { create(:provider) }
  let(:user) { create(:user, first_name: "Current", last_name: "User", providers: [provider], last_login_date_utc: 1.year.ago) }

  before { login_user(user) }

  describe "GET /publish/organisations/:code/users" do
    it "sorts by name and shows the managing users callout" do
      create(:user, first_name: "Zoe", last_name: "Zebra", providers: [provider], last_login_date_utc: 1.day.ago)
      create(:user, first_name: "Ada", last_name: "Aardvark", providers: [provider], last_login_date_utc: nil)

      get publish_provider_users_path(provider.provider_code)

      table = response.body[/<tbody.*?<\/tbody>/m]
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Add a user")
      expect(response.body).to include("Ada Aardvark")
      expect(response.parsed_body.at_css("a[href='#{publish_provider_user_path(provider.provider_code, user.id)}']")).to be_nil
      expect(response.body).to include("<strong>Name A to Z</strong>")
      expect(response.body).to include("Most recently signed in")
      expect(response.body).to include("Managing users")
      expect(response.body).to include("You can click &#39;Remove user&#39; to remove those who no longer work at your organisation, or need access to Publish.")
      expect(table.index("Ada Aardvark")).to be < table.index("Current User")
      expect(table.index("Current User")).to be < table.index("Zoe Zebra")
    end

    it "sorts by most recently signed in, with people who have never signed in last" do
      recent = create(:user, first_name: "Recent", last_name: "Person", providers: [provider], last_login_date_utc: 1.hour.ago)
      never = create(:user, first_name: "Never", last_name: "Signed", providers: [provider], last_login_date_utc: nil)

      get publish_provider_users_path(provider.provider_code, sort: "last_signed_in")

      table = response.body[/<tbody.*?<\/tbody>/m]
      expect(response.body).to include("<strong>Most recently signed in</strong>")
      expect(table.index(recent.full_name)).to be < table.index(never.full_name)
      expect(table.index(user.full_name)).to be < table.index(never.full_name)
    end

    it "shows 20 users on the first page" do
      create_list(:user, 20, providers: [provider])

      get publish_provider_users_path(provider.provider_code)

      expect(response.body.scan('class="govuk-table__row"').size).to eq(21)
    end
  end

  describe "GET /publish/organisations/:code/users/:id" do
    it "is not available" do
      get publish_provider_user_path(provider.provider_code, user.id)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "add user return to support" do
    let(:admin) { create(:user, :admin) }
    let(:next_provider) { create(:provider, :next_recruitment_cycle) }
    let!(:current_cycle_provider) { create(:provider, provider_code: next_provider.provider_code) }

    before { login_user(admin) }

    it "keeps return_to=support on the personal details and check answers pages" do
      get new_publish_provider_user_path(
        provider_code: provider.provider_code,
        return_to: "support",
        support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
      )

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider),
      )
      expect(response.body).to include("return_to=support")
      expect(response.body).to include("support_return%5Brecruitment_cycle_year%5D=#{provider.recruitment_cycle_year}")

      stash_new_user_form(admin)

      get publish_provider_check_user_path(
        provider_code: provider.provider_code,
        return_to: "support",
        support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
      )

      expect(response).to have_http_status(:ok)
      # Back stays on the previous wizard step and keeps return_to; Cancel exits to Support.
      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        new_publish_provider_user_path(
          provider_code: provider.provider_code,
          return_to: "support",
          support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
        ),
      )
      expect(response.body).to include(
        support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider),
      )
    end

    it "uses recruitment_cycle_year from params over the session cycle year" do
      get publish_provider_recruitment_cycle_path(current_cycle_provider.provider_code, current_cycle_provider.recruitment_cycle_year)

      get new_publish_provider_user_path(
        provider_code: next_provider.provider_code,
        return_to: "support",
        support_return: { recruitment_cycle_year: next_provider.recruitment_cycle_year },
      )

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        support_recruitment_cycle_provider_users_path(next_provider.recruitment_cycle_year, next_provider),
      )
      expect(response.body).to include("support_return%5Brecruitment_cycle_year%5D=#{next_provider.recruitment_cycle_year}")

      stash_new_user_form(admin)

      put publish_provider_check_user_path(
        provider_code: next_provider.provider_code,
        return_to: "support",
        support_return: { recruitment_cycle_year: next_provider.recruitment_cycle_year },
      ), params: { publish_user_form: { email: "ada@example.com" } }

      expect(response).to redirect_to(
        support_recruitment_cycle_provider_users_path(next_provider.recruitment_cycle_year, next_provider),
      )
      expect(next_provider.users.reload.exists?(email: "ada@example.com")).to be(true)
      expect(current_cycle_provider.users.reload.exists?(email: "ada@example.com")).to be(false)
    end

    it "keeps return_to=support on the form after a validation error" do
      post publish_provider_users_path(
        provider.provider_code,
        return_to: "support",
        support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
      ), params: { publish_user_form: { first_name: "", last_name: "", email: "" } }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("return_to=support")
      expect(response.body).to include(
        support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider),
      )
    end

    it "redirects to the support users tab after adding a user" do
      stash_new_user_form(admin)

      put publish_provider_check_user_path(
        provider_code: provider.provider_code,
        return_to: "support",
        support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
      ), params: { publish_user_form: { email: "ada@example.com" } }

      expect(response).to redirect_to(
        support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider),
      )
      expect(flash[:success]).to eq(I18n.t("success.user_added"))
      expect(provider.users.reload.exists?(email: "ada@example.com")).to be(true)
    end

    it "returns to the support users list with page and sort" do
      list_state = {
        recruitment_cycle_year: provider.recruitment_cycle_year,
        page: 3,
        sort: "last_signed_in",
      }

      get new_publish_provider_user_path(
        provider_code: provider.provider_code,
        return_to: "support",
        support_return: list_state,
      )

      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
          page: 3,
          sort: "last_signed_in",
        ),
      )
      expect(response.body).to include("support_return%5Bpage%5D=3")
      expect(response.body).to include("support_return%5Bsort%5D=last_signed_in")

      stash_new_user_form(admin)

      put publish_provider_check_user_path(
        provider_code: provider.provider_code,
        return_to: "support",
        support_return: list_state,
      ), params: { publish_user_form: { email: "ada@example.com" } }

      expect(response).to redirect_to(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
          page: 3,
          sort: "last_signed_in",
        ),
      )
    end

    it "still redirects to the publish users index without return_to" do
      stash_new_user_form(admin)

      put publish_provider_check_user_path(provider_code: provider.provider_code),
          params: { publish_user_form: { email: "ada@example.com" } }

      expect(response).to redirect_to(publish_provider_users_path(provider.provider_code))
      expect(flash[:success]).to eq(I18n.t("success.user_added"))
    end

    it "ignores return_to=support for non-admin users" do
      login_user(user)

      get new_publish_provider_user_path(
        provider_code: provider.provider_code,
        return_to: "support",
        support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
      )

      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        publish_provider_users_path(provider.provider_code),
      )
      expect(response.body).not_to include("return_to=support")
    end

    it "ignores a non-hash support_return without erroring" do
      get new_publish_provider_user_path(
        provider_code: provider.provider_code,
        return_to: "support",
        support_return: "not-a-hash",
      )

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        support_recruitment_cycle_provider_users_path(provider.recruitment_cycle_year, provider),
      )
      expect(response.body).to include("return_to=support")
      expect(response.body).not_to include("support_return")
    end
  end

  describe "add user after switching to the next cycle" do
    let(:next_provider) { create(:provider, :next_recruitment_cycle) }
    let(:user) { create(:user, providers: [next_provider]) }

    before do
      next_provider.recruitment_cycle.update!(available_in_publish_from: 1.hour.ago)
      get publish_provider_recruitment_cycle_path(next_provider.provider_code, next_provider.recruitment_cycle_year)
    end

    it "uses the session cycle on the check page as well as the new user page" do
      get new_publish_provider_user_path(provider_code: next_provider.provider_code)

      expect(response).to have_http_status(:ok)

      stash_new_user_form(user)

      get publish_provider_check_user_path(provider_code: next_provider.provider_code)

      expect(response).to have_http_status(:ok)

      put publish_provider_check_user_path(provider_code: next_provider.provider_code),
          params: { publish_user_form: { email: "ada@example.com" } }

      expect(response).to redirect_to(publish_provider_users_path(next_provider.provider_code))
      expect(next_provider.users.reload.exists?(email: "ada@example.com")).to be(true)
    end
  end

  describe "remove user return to support" do
    let(:admin) { create(:user, :admin) }
    let(:provider_user) { create(:user, providers: [provider]) }

    before { login_user(admin) }

    it "keeps return_to=support on the delete confirmation page" do
      back_to = support_recruitment_cycle_provider_user_path(
        provider.recruitment_cycle_year,
        provider,
        provider_user,
      )

      get delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
        return_to: "support",
        support_return: { back_to:, recruitment_cycle_year: provider.recruitment_cycle_year },
      )

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(
        ERB::Util.html_escape("Are you sure you want to remove #{provider_user.full_name} from #{provider.provider_name}?"),
      )
      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(back_to)
      expect(response.body).to include("return_to=support")
    end

    it "links back to the support users list when opened from the index" do
      back_to = support_recruitment_cycle_provider_users_path(
        provider.recruitment_cycle_year,
        provider,
        page: 2,
        sort: "last_signed_in",
      )

      get delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
        return_to: "support",
        support_return: {
          back_to:,
          recruitment_cycle_year: provider.recruitment_cycle_year,
          page: 2,
          sort: "last_signed_in",
        },
      )

      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(back_to)
      expect(response.body).to include("support_return%5Bsort%5D=last_signed_in")
    end

    it "ignores an external back_to and falls back to the support list" do
      get delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
        return_to: "support",
        support_return: {
          back_to: "https://evil.example/phish",
          recruitment_cycle_year: provider.recruitment_cycle_year,
        },
      )

      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
        ),
      )
    end

    it "ignores a back_to that browsers read as an external host" do
      get delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
        return_to: "support",
        support_return: {
          back_to: "/\\evil.example/phish",
          recruitment_cycle_year: provider.recruitment_cycle_year,
        },
      )

      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
        ),
      )
    end

    it "returns to the support users list after removal" do
      # Outer `user` is also on the provider; 20 more => 22 before removal, 21 after (page 2 remains).
      create_list(:user, 20, providers: [provider])

      delete delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
        return_to: "support",
        support_return: {
          # back_to may be the show page; destroy must still use completion_path (list).
          back_to: support_recruitment_cycle_provider_user_path(
            provider.recruitment_cycle_year,
            provider,
            provider_user,
          ),
          recruitment_cycle_year: provider.recruitment_cycle_year,
          page: 2,
          sort: "last_signed_in",
        },
      )

      expect(response).to redirect_to(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
          page: 2,
          sort: "last_signed_in",
        ),
      )
      expect(flash[:success]).to eq(
        I18n.t(
          "publish.users.destroy.removed_other",
          name: provider_user.full_name,
          provider_name: provider.provider_name,
        ),
      )
      expect(provider.users.reload).not_to include(provider_user)
    end

    it "keeps the support return page after removal for Support to handle overflow" do
      # Outer `user` + provider_user + 19 => 21 before removal, 20 after (page 2 is empty).
      create_list(:user, 19, providers: [provider])

      delete delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
        return_to: "support",
        support_return: {
          recruitment_cycle_year: provider.recruitment_cycle_year,
          page: 2,
        },
      )

      expect(response).to redirect_to(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
          page: 2,
        ),
      )
      expect(provider.users.reload).not_to include(provider_user)
    end

    it "still redirects to the publish users index without return_to" do
      delete delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
      )

      expect(response).to redirect_to(publish_provider_users_path(provider.provider_code))
      expect(flash[:success]).to eq(
        I18n.t(
          "publish.users.destroy.removed_other",
          name: provider_user.full_name,
          provider_name: provider.provider_name,
        ),
      )
    end

    it "uses the yourself flash when an admin removes themselves via support return" do
      admin_on_provider = create(:user, :admin, providers: [provider])
      login_user(admin_on_provider)

      delete delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: admin_on_provider.id,
        return_to: "support",
        support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
      )

      expect(response).to redirect_to(
        support_recruitment_cycle_provider_users_path(
          provider.recruitment_cycle_year,
          provider,
        ),
      )
      expect(flash[:success]).to eq(
        I18n.t(
          "publish.users.destroy.removed_yourself",
          provider_name: provider.provider_name,
        ),
      )
      expect(provider.users.reload).not_to include(admin_on_provider)
    end

    it "ignores return_to=support for non-admin users" do
      login_user(user)

      get delete_publish_provider_user_path(
        provider_code: provider.provider_code,
        id: provider_user.id,
        return_to: "support",
        support_return: { recruitment_cycle_year: provider.recruitment_cycle_year },
      )

      expect(response.parsed_body.at_css(".govuk-back-link")["href"]).to eq(
        publish_provider_users_path(provider.provider_code),
      )
      expect(response.body).not_to include("return_to=support")
    end
  end

  def stash_new_user_form(current_user)
    Publish::UserForm.new(
      current_user,
      User.new,
      params: { first_name: "Ada", last_name: "Lovelace", email: "ada@example.com" },
    ).stash
  end
end
