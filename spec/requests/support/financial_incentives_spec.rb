# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Support financial incentives" do
  include DfESignInUserHelper

  let(:ancient_greek) { find_or_create(:secondary_subject, :ancient_greek, financial_incentive_displayed: false) }
  let(:published_incentive) do
    create(:financial_incentive, subject: ancient_greek, year: 2027, displayed: true, bursary_amount: "20000")
  end
  let(:upcoming_incentive) do
    create(:financial_incentive, :hidden, subject: ancient_greek, year: 2028)
  end

  before do
    host! URI(Settings.base_url).host
    login_user(create(:user, :admin))
    FinancialIncentive.where(subject: ancient_greek).delete_all
  end

  it "uses the recruitment cycle in the edit title for a published incentive" do
    get edit_support_financial_incentive_path(published_incentive, year: published_incentive.year)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Edit financial incentives for the 2026-2027 recruitment cycle")
  end

  it "uses the recruitment cycle in the edit title for an upcoming incentive" do
    get edit_support_financial_incentive_path(upcoming_incentive, year: upcoming_incentive.year)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Edit financial incentives for the 2027-2028 recruitment cycle")
    expect(response.body).not_to include("Changes to this incentive will be visible to candidates when the feature flag is active.")
  end

  it "asks for confirmation before updating a published incentive" do
    patch support_financial_incentive_path(published_incentive, year: published_incentive.year),
          params: incentive_params(bursary_amount: "25000")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Are you sure you want to update Ancient Greek financial incentives on Find?")
    expect(response.body).to include("is activated, these changes will go live and be visible to candidates immediately.")
    expect(response.parsed_body.at_css("main a[href='#{support_feature_flags_path}']").text).to eq("financial incentives feature flag")
    expect(response.body).to include("If the feature flag is deactivated, the changes will remain behind the feature flag until it is activated.")
    expect(response.body).to include("Update Ancient Greek financial incentives for the 2026-2027 recruitment cycle")
    expect(response.body).not_to include("These changes will be visible to candidates when the feature flag is active.")
    expect(published_incentive.reload.bursary_amount).to eq("20000")
  end

  it "says the changes are live when the feature flag is activated" do
    FeatureFlag.activate(:bursaries_and_scholarships_announced)

    patch support_financial_incentive_path(published_incentive, year: published_incentive.year),
          params: incentive_params(bursary_amount: "25000", confirmed: true)

    expect(response).to redirect_to(year_support_financial_incentives_path(2027))
    follow_redirect!
    expect(response.body).to include("Ancient Greek financial incentives have been updated")
    expect(response.body).to include("If the financial incentives feature flag is activated, these changes are now live and visible to candidates.")
    expect(response.body).not_to include("If the feature flag is deactivated, the changes will remain behind the feature flag until it is activated.")
  ensure
    FeatureFlag.deactivate(:bursaries_and_scholarships_announced)
  end

  it "says the changes stay behind the feature flag when it is deactivated" do
    patch support_financial_incentive_path(published_incentive, year: published_incentive.year),
          params: incentive_params(bursary_amount: "25000", confirmed: true)

    expect(response).to redirect_to(year_support_financial_incentives_path(2027))
    follow_redirect!
    expect(response.body).to include("Ancient Greek financial incentives have been updated")
    expect(response.body).to include("If the feature flag is deactivated, the changes will remain behind the feature flag until it is activated.")
    expect(response.body).not_to include("these changes are now live and visible to candidates")
  end

  it "updates an upcoming incentive without a confirmation page" do
    patch support_financial_incentive_path(upcoming_incentive, year: upcoming_incentive.year),
          params: incentive_params(bursary_amount: "1000")

    expect(response).to redirect_to(year_support_financial_incentives_path(2028))
    follow_redirect!
    expect(response.body).to include("Financial incentive for Ancient Greek updated")
    expect(response.body).not_to include("Ancient Greek financial incentives have been updated")
    expect(upcoming_incentive.reload.bursary_amount).to eq("1000")
  end

  def incentive_params(bursary_amount:, confirmed: nil)
    {
      confirmed:,
      financial_incentive: {
        bursary_amount:,
        scholarship: "",
        early_career_payments: "",
        non_uk_bursary_eligible: "false",
        non_uk_scholarship_eligible: "false",
        subject_knowledge_enhancement_course_available: "false",
        degree_dependent: "false",
      },
    }
  end
end
