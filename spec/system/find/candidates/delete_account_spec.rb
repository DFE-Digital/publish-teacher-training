# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Deleting a candidate account", service: :find do
  before do
    FeatureFlag.activate(:candidate_accounts)
    CandidateAuthHelper.mock_auth
  end

  scenario "A signed-in candidate deletes their Find account" do
    when_i_sign_in
    and_i_have_saved_a_course_a_recent_search_and_an_email_alert
    when_i_visit_your_account_from_the_navigation
    then_i_see_the_sign_in_details_and_delete_sections

    when_i_follow_the_delete_link
    and_i_confirm_the_deletion_and_am_emailed_a_confirmation

    then_i_am_signed_out_on_the_homepage_with_a_success_banner
    and_my_candidate_record_is_gone_with_a_deletion_receipt
  end

  scenario "A signed-out visitor cannot reach the account page" do
    visit find_candidate_account_path

    expect(page).to have_current_path(find_root_path)
    expect(page).to have_content("You must sign in to visit that page.")
  end

  def when_i_sign_in
    visit "/"
    click_link_or_button "Sign in"
    expect(page).to have_content("You have been successfully signed in.")
    @candidate = Candidate.find_by!(email_address: "candidateemail@example.com")
  end

  def and_i_have_saved_a_course_a_recent_search_and_an_email_alert
    create(:saved_course, candidate: @candidate)
    create(:recent_search, find_candidate: @candidate)
    create(:email_alert, candidate: @candidate)
  end

  def when_i_visit_your_account_from_the_navigation
    within ".govuk-service-navigation__container" do
      click_link "Your account"
    end
  end

  def then_i_see_the_sign_in_details_and_delete_sections
    expect(page).to have_css("h1", text: "Your account")
    expect(page).to have_css("h2", text: "Change your sign in details")
    expect(page).to have_link("Change the sign in details for your GOV.UK One Login account", href: Settings.one_login.profile_url)
    expect(page).to have_css("h2", text: "Delete your account")
  end

  def when_i_follow_the_delete_link
    click_link "Delete your Find teacher training courses account"
    expect(page).to have_css("h1", text: "Delete your account")
    expect(page).to have_link("Cancel", href: find_candidate_account_path)
  end

  def and_i_confirm_the_deletion_and_am_emailed_a_confirmation
    expect { click_button "Delete your account" }
      .to have_enqueued_mail(CandidateMailer, :account_deleted).with("candidateemail@example.com")
  end

  def then_i_am_signed_out_on_the_homepage_with_a_success_banner
    expect(page).to have_current_path(find_root_path)
    within ".govuk-notification-banner--success" do
      expect(page).to have_content("Account deleted")
      expect(page).to have_content("Your Find teacher training courses account has been deleted.")
      expect(page).to have_link("GOV.UK One Login", href: Settings.one_login.profile_url)
    end
    expect(page).to have_selector(:link_or_button, "Sign in")
  end

  def and_my_candidate_record_is_gone_with_a_deletion_receipt
    expect(Candidate.exists?(@candidate.id)).to be(false)
    expect(DeletedEntity.exists?(entity_name: Candidate.table_name, entity_id: @candidate.id)).to be(true)
  end
end
