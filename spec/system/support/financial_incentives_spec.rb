# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Financial incentives support", travel: mid_cycle(2027) do
  include DfESignInUserHelper
  include SettingsPageSpecsHelper

  before do
    given_a_support_user_exists
    sign_in_system_test(user: support_user)
    and_the_current_year_has_no_financial_incentives
    and_the_next_year_has_no_financial_incentives
  end

  scenario "creating a new year from the landing page and adding an incentive for a subject without one" do
    given_i_visit_the_support_settings_page
    when_i_click_financial_incentives
    then_i_see_the_financial_incentives_landing_page
    and_i_see_the_current_year_link
    and_i_see_the_create_button_for_the_next_year

    when_i_create_financial_incentives_for_the_next_year
    then_financial_incentives_are_created_for_all_active_subjects
    and_discontinued_subjects_do_not_get_financial_incentives
    and_i_am_on_the_next_year_page

    given_mathematics_has_no_financial_incentive_for_the_next_year
    when_i_visit_the_next_year_financial_incentives_page
    then_i_see_mathematics_with_only_a_change_link

    when_i_add_a_financial_incentive_for_mathematics
    then_mathematics_has_a_hidden_financial_incentive_for_the_next_year
  end

  scenario "publishing a year when a subject has no incentive for it" do
    given_the_current_year_has_hidden_financial_incentives
    and_mathematics_has_no_financial_incentive_for_the_current_year
    when_i_visit_the_current_year_financial_incentives_page
    and_i_choose_to_make_the_current_year_visible
    when_i_confirm_the_year_should_be_visible
    then_the_current_year_is_visible
    and_mathematics_still_has_no_financial_incentive_for_the_current_year
  end

  scenario "adding an incentive for a subject in a published year" do
    given_the_current_year_has_visible_financial_incentives
    and_mathematics_has_no_financial_incentive_for_the_current_year
    when_i_visit_the_current_year_financial_incentives_page
    and_i_add_a_financial_incentive_for_mathematics_in_the_current_year
    then_mathematics_has_a_visible_financial_incentive_for_the_current_year
  end

  scenario "publishing a year and confirming edits to a visible incentive" do
    given_the_current_year_has_hidden_financial_incentives
    and_physics_has_no_incentive_amounts
    when_i_visit_the_current_year_financial_incentives_page
    and_i_choose_to_make_the_current_year_visible
    then_i_see_the_publish_confirmation_page

    when_i_confirm_the_year_should_be_visible
    then_the_current_year_is_visible
    and_physics_has_a_visible_financial_incentive

    when_i_edit_the_physics_financial_incentive
    and_i_change_the_bursary_amount
    then_i_see_the_visible_incentive_confirmation_page

    when_i_confirm_the_financial_incentive_changes
    then_the_physics_financial_incentive_is_updated
  end

  scenario "marking a subject's incentive as degree dependent" do
    given_the_current_year_has_visible_financial_incentives
    and_physics_has_a_bursary_amount
    when_i_visit_the_current_year_financial_incentives_page
    when_i_edit_the_physics_financial_incentive
    and_i_mark_the_incentive_as_degree_dependent
    then_i_see_degree_dependent_on_the_confirmation_page("Yes")

    when_i_confirm_the_financial_incentive_changes
    then_physics_shows_degree_dependent_on_the_financial_incentives_page("Yes")

    when_i_edit_the_physics_financial_incentive
    and_i_unmark_the_incentive_as_degree_dependent
    then_i_see_degree_dependent_on_the_confirmation_page("No")

    when_i_confirm_the_financial_incentive_changes
    then_physics_shows_degree_dependent_on_the_financial_incentives_page("")
  end

  scenario "showing the published tag for years with displayed incentives" do
    given_the_current_year_has_visible_financial_incentives
    when_i_visit_the_financial_incentives_landing_page
    then_i_see_the_current_year_link_with_a_published_tag
    and_i_do_not_see_the_incentives_table

    when_i_visit_the_current_year_financial_incentives_page
    then_i_see_the_published_tag_in_the_page_heading
    then_i_do_not_see_the_status_column
    and_i_see_the_action_column
  end

  scenario "hiding the status column when all incentives share a status and blanking empty cells" do
    given_the_current_year_has_hidden_financial_incentives
    and_physics_has_no_incentive_amounts
    and_mathematics_has_a_bursary_amount
    when_i_visit_the_current_year_financial_incentives_page
    then_i_do_not_see_the_status_column
    and_i_see_the_action_column
    and_physics_amount_and_eligibility_cells_are_blank
    and_mathematics_eligibility_cells_are_blank
    and_i_do_not_see_none_or_no_in_the_incentives_table
  end

  scenario "showing the status column when incentives have different statuses" do
    given_the_current_year_has_hidden_financial_incentives
    and_physics_is_the_only_visible_financial_incentive
    when_i_visit_the_current_year_financial_incentives_page
    then_i_see_the_status_column
  end

  scenario "a subject without an incentive has no status and does not affect the status column" do
    given_the_current_year_has_hidden_financial_incentives
    and_mathematics_has_no_financial_incentive_for_the_current_year
    when_i_visit_the_current_year_financial_incentives_page
    then_i_do_not_see_the_status_column
  end

  scenario "hiding the action column and publish button for previous recruitment cycles" do
    given_the_previous_year_has_financial_incentives
    when_i_visit_the_previous_year_financial_incentives_page
    then_i_see_the_previous_cycle_heading_without_current_year
    then_i_do_not_see_the_action_column
    and_i_do_not_see_change_links
    and_i_do_not_see_the_make_visible_button_for_the_previous_year
  end

  scenario "visiting an unsupported year redirects to the landing page" do
    when_i_visit_the_financial_incentives_page_with_year(9999)
    then_i_see_the_financial_incentives_landing_page
  end

  scenario "I can navigate back to the settings page via the backlink" do
    given_i_visit_the_support_settings_page
    when_i_click_financial_incentives
    then_i_see_the_backlink_to_the_settings_page
    then_i_click_back_button
    then_i_am_on_the_settings_page
  end

private

  attr_reader :support_user, :mathematics, :physics_incentive

  def given_a_support_user_exists
    @support_user = create(:user, :admin)
  end

  def and_the_current_year_has_no_financial_incentives
    FinancialIncentive.for_year(current_year).delete_all
  end

  def and_the_next_year_has_no_financial_incentives
    FinancialIncentive.for_year(next_year).delete_all
  end

  def given_i_visit_the_support_settings_page
    visit support_settings_path
  end

  def when_i_click_financial_incentives
    click_on "Financial incentives"
  end

  def when_i_visit_the_financial_incentives_landing_page
    visit support_financial_incentives_path
  end

  def then_i_see_the_financial_incentives_landing_page
    expect(page).to have_current_path(support_financial_incentives_path)
    expect(page).to have_css("h1", text: "Financial incentives")
    expect(page).to have_css("h2", text: "Recruitment cycles")
    expect(page).to have_link("financial incentives feature flag", href: support_feature_flags_path)
    expect(page).to have_content("recruitment cycle marked as 'Published'")
    expect(page).to have_content("If the feature flag is deactivated")
  end

  def and_i_see_the_current_year_link
    expect(page).to have_link(current_year_label, href: year_support_financial_incentives_path(current_year))
  end

  def and_i_see_the_create_button_for_the_next_year
    expect(page).to have_button("Create financial incentives for #{next_year_range}")
  end

  def when_i_create_financial_incentives_for_the_next_year
    click_link_or_button "Create financial incentives for #{next_year_range}"
  end

  def then_financial_incentives_are_created_for_all_active_subjects
    within(".govuk-notification-banner--success") do
      expect(page).to have_css(
        ".govuk-notification-banner__heading",
        text: "Financial incentives created for the #{next_year_range} recruitment cycle",
      )
      expect(page).to have_css(
        "p.govuk-body",
        text: "The currently visible financial incentives have been copied to this cycle.",
      )
    end
    expect(page).to have_no_content("translation missing")
    expect(FinancialIncentive.for_year(next_year).where(subject: Subject.active).count).to eq(Subject.active.count)
  end

  def and_discontinued_subjects_do_not_get_financial_incentives
    expect(FinancialIncentive.for_year(next_year).where(subject_id: DiscontinuedSubject.select(:id))).to be_empty
  end

  def and_i_am_on_the_next_year_page
    expect(page).to have_current_path(year_support_financial_incentives_path(next_year))
  end

  def given_mathematics_has_no_financial_incentive_for_the_next_year
    @mathematics = Subject.find_by!(subject_name: "Mathematics")
    FinancialIncentive.find_by!(subject: mathematics, year: next_year).destroy!
  end

  def when_i_visit_the_next_year_financial_incentives_page
    visit year_support_financial_incentives_path(next_year)
  end

  def when_i_visit_the_current_year_financial_incentives_page
    visit year_support_financial_incentives_path(current_year)
  end

  def when_i_visit_the_financial_incentives_page_with_year(year)
    visit year_support_financial_incentives_path(year)
  end

  def then_i_see_mathematics_with_only_a_change_link
    expect(page).to have_no_content("Missing")
    expect(page).to have_no_button("Create blank incentive")

    within("tr", text: mathematics.subject_name) do
      expect(page).to have_link("Change")
      expect(page.all("td, th").map(&:text).reject(&:empty?)).to eq([mathematics.subject_name, "Change"])
    end
  end

  def when_i_add_a_financial_incentive_for_mathematics
    within("tr", text: mathematics.subject_name) do
      click_link_or_button "Change"
    end

    expect(page).to have_css("h1", text: "Add #{next_year} financial incentive")
    fill_in "Bursary amount", with: "5000"
    click_link_or_button "Add financial incentive"
  end

  def then_mathematics_has_a_hidden_financial_incentive_for_the_next_year
    expect(page).to have_content("Financial incentive for Mathematics added")
    expect(page).to have_no_content("translation missing")

    incentive = financial_incentive_for(mathematics, year: next_year)
    expect(incentive).not_to be_displayed
    expect(incentive.bursary_amount).to eq("5000")
    expect(page).to have_current_path(year_support_financial_incentives_path(next_year))
  end

  def and_mathematics_has_no_financial_incentive_for_the_current_year
    @mathematics = Subject.find_by!(subject_name: "Mathematics")
    FinancialIncentive.find_by!(subject: mathematics, year: current_year).destroy!
  end

  def and_mathematics_still_has_no_financial_incentive_for_the_current_year
    expect(FinancialIncentive.find_by(subject: mathematics, year: current_year)).to be_nil
    expect(financial_incentive_for(physics, year: current_year)).to be_displayed
  end

  def and_i_add_a_financial_incentive_for_mathematics_in_the_current_year
    within("tr", text: mathematics.subject_name) do
      click_link_or_button "Change"
    end

    fill_in "Bursary amount", with: "5000"
    click_link_or_button "Add financial incentive"
  end

  def then_mathematics_has_a_visible_financial_incentive_for_the_current_year
    expect(page).to have_content("Financial incentive for Mathematics added")
    expect(financial_incentive_for(mathematics, year: current_year)).to be_displayed
  end

  def given_the_current_year_has_hidden_financial_incentives
    FinancialIncentives::CreateYearService.call(year: current_year)
  end

  def and_physics_has_no_incentive_amounts
    financial_incentive_for(physics, year: current_year).update!(
      bursary_amount: nil,
      scholarship: nil,
      early_career_payments: nil,
    )
  end

  def and_physics_has_a_bursary_amount
    financial_incentive_for(physics, year: current_year).update!(bursary_amount: "1000")
  end

  def and_mathematics_has_a_bursary_amount
    @mathematics = Subject.find_by!(subject_name: "Mathematics")
    financial_incentive_for(mathematics, year: current_year).update!(bursary_amount: "1000")
  end

  def and_physics_is_the_only_visible_financial_incentive
    financial_incentive_for(physics, year: current_year).display!
  end

  def given_the_previous_year_has_financial_incentives
    FinancialIncentive.for_year(previous_year).delete_all
    FinancialIncentives::CreateYearService.call(year: previous_year)
  end

  def when_i_visit_the_previous_year_financial_incentives_page
    visit year_support_financial_incentives_path(previous_year)
  end

  def then_i_see_the_published_tag_in_the_page_heading
    expect(page).to have_css("h1", exact_text: "Financial incentives")
    expect(page).to have_css("h2", text: "Recruitment cycle #{FinancialIncentive.year_range(current_year)} - Current year")
    expect(page).to have_no_css("h1 .govuk-tag")
    expect(page).to have_css("h2 .govuk-tag", text: "Published")
  end

  def then_i_see_the_previous_cycle_heading_without_current_year
    expect(page).to have_css("h1", exact_text: "Financial incentives")
    expect(page).to have_css("h2", exact_text: "Recruitment cycle #{FinancialIncentive.year_range(previous_year)}")
    expect(page).to have_no_content("Current year")
  end

  def and_i_do_not_see_the_make_visible_button_for_the_previous_year
    expect(page).to have_no_link("Publish financial incentives on Find")
  end

  def then_i_do_not_see_the_status_column
    expect(page).to have_no_css("th", text: "Status")
    expect(page).to have_no_content("Hidden")
    expect(page).to have_no_content("Visible")
  end

  def then_i_see_the_status_column
    expect(page).to have_css("th", text: "Status")
  end

  def and_i_see_the_action_column
    expect(page).to have_css("th", text: "Action")
    expect(page).to have_link("Change")
  end

  def then_i_do_not_see_the_action_column
    expect(page).to have_no_css("th", text: "Action")
  end

  def and_i_do_not_see_change_links
    expect(page).to have_no_link("Change")
  end

  def and_physics_amount_and_eligibility_cells_are_blank
    row = table_row_for(physics)

    ["Bursary", "Scholarship", "Early career payments", "Non-UK bursary", "Non-UK scholarship", "SKE", "Degree dependent"].each do |heading|
      expect(row.fetch(heading)).to eq(""), "expected #{heading} to be blank but was #{row.fetch(heading).inspect}"
    end
  end

  def and_mathematics_eligibility_cells_are_blank
    row = table_row_for(mathematics)

    expect(row.fetch("Bursary")).to eq("£1,000")
    ["Non-UK bursary", "Non-UK scholarship", "SKE", "Degree dependent"].each do |heading|
      expect(row.fetch(heading)).to eq("")
    end
  end

  def table_row_for(subject)
    headings = page.all("thead th").map(&:text)
    cells = page.find("tbody tr", text: subject.subject_name).all("td, th").map(&:text)
    headings.zip(cells).to_h
  end

  def and_i_do_not_see_none_or_no_in_the_incentives_table
    page.all("tbody td").map(&:text).each do |cell|
      expect(cell).not_to eq("None")
      expect(cell).not_to eq("No")
    end
  end

  def and_i_choose_to_make_the_current_year_visible
    click_link_or_button "Publish financial incentives on Find"
  end

  def then_i_see_the_publish_confirmation_page
    expect(page).to have_css("h1", text: "Publish financial incentives on Find")
    expect(page).to have_css(".govuk-inset-text", text: "Financial incentives for the #{FinancialIncentive.year_range(current_year)} recruitment cycle")
    expect(page).to have_link("financial incentives feature flag", href: support_feature_flags_path)
    expect(page).to have_content("They will be visible to candidates immediately.")
    expect(page).to have_content("the public API will serve them immediately. Find will only show them once the feature flag is activated")
    expect(page).to have_button("Publish financial incentives for the #{FinancialIncentive.year_range(current_year)} recruitment cycle")
    expect(page).to have_no_content("translation missing")
  end

  def when_i_confirm_the_year_should_be_visible
    click_link_or_button "Publish financial incentives for the #{FinancialIncentive.year_range(current_year)} recruitment cycle"
  end

  def then_the_current_year_is_visible
    expect(page).to have_css(".govuk-notification-banner--success", text: "Financial incentives for the #{FinancialIncentive.year_range(current_year)} recruitment cycle have been published")
    expect(page).to have_css(".govuk-notification-banner__content p.govuk-body", count: 2)
    expect(page).to have_link("financial incentives feature flag", href: support_feature_flags_path)
    expect(page).to have_content("the public API is already serving these financial incentives")
  end

  def and_physics_has_a_visible_financial_incentive
    @physics_incentive = financial_incentive_for(physics, year: current_year)
    expect(physics_incentive).to be_displayed
  end

  def when_i_edit_the_physics_financial_incentive
    within("tr", text: physics.subject_name) do
      click_link_or_button "Change"
    end

    expect(page).to have_content("Edit financial incentives for the 2026 to 2027 recruitment cycle")
  end

  def and_i_change_the_bursary_amount
    fill_in "Bursary amount", with: "12345"
    click_link_or_button "Update"
  end

  def then_i_see_the_visible_incentive_confirmation_page
    expect(page).to have_content("Are you sure you want to update Physics financial incentives on Find?")
    expect(page).to have_content("If the financial incentives feature flag is activated, these changes will go live and be visible to candidates immediately.")
    expect(page).to have_content("If the feature flag is deactivated, the changes will remain behind the feature flag until it is activated.")
    expect(page).to have_button("Update Physics financial incentives for the 2026 to 2027 recruitment cycle")
    expect(page).to have_no_content("These changes will be visible to candidates when the feature flag is active.")
    expect(page).to have_content("£12,345")
    within_summary_row("Scholarship") do
      expect(page).to have_content("None")
    end
    expect(page).to have_no_content("translation missing")
  end

  def when_i_confirm_the_financial_incentive_changes
    click_link_or_button "Update Physics financial incentives for the 2026 to 2027 recruitment cycle"
  end

  def then_the_physics_financial_incentive_is_updated
    expect(page).to have_content("Physics financial incentives have been updated")
    expect(page).to have_content("The changes will remain behind the feature flag until it is activated.")
    expect(physics_incentive.reload.bursary_amount).to eq("12345")
  end

  def given_the_current_year_has_visible_financial_incentives
    given_the_current_year_has_hidden_financial_incentives
    FinancialIncentives::PublishYearService.call(year: current_year)
  end

  def then_i_see_the_current_year_link_with_a_published_tag
    within("li", text: current_year_label) do
      expect(page).to have_link(current_year_label, href: year_support_financial_incentives_path(current_year))
      expect(page).to have_content("Published")
    end
  end

  def and_i_do_not_see_the_incentives_table
    expect(page).to have_no_table
    expect(page).to have_no_content("Bursary")
  end

  def and_i_mark_the_incentive_as_degree_dependent
    check "Incentive amount depends on the candidate's degree"
    click_link_or_button "Update"
  end

  def and_i_unmark_the_incentive_as_degree_dependent
    uncheck "Incentive amount depends on the candidate's degree"
    click_link_or_button "Update"
  end

  def then_i_see_degree_dependent_on_the_confirmation_page(value)
    within_summary_row("Degree dependent") do
      expect(page).to have_content(value)
    end
  end

  def then_physics_shows_degree_dependent_on_the_financial_incentives_page(value)
    expect(page).to have_content("Physics financial incentives have been updated")

    headings = page.all("thead th").map(&:text)
    physics_cells = page.find("tbody tr", text: physics.subject_name).all("td, th").map(&:text)
    expect(headings.zip(physics_cells).to_h).to include("Degree dependent" => value)
  end

  def current_year
    @current_year ||= FinancialIncentive.current_year
  end

  def previous_year
    @previous_year ||= current_year - 1
  end

  def next_year
    @next_year ||= Find::CycleTimetable.next_year
  end

  def next_year_range
    "2027 to 2028"
  end

  def current_year_label
    "2026 to 2027 - current"
  end

  def physics
    @physics ||= Subject.find_by!(subject_name: "Physics")
  end

  def financial_incentive_for(subject, year:)
    FinancialIncentive.find_by!(subject:, year:)
  end
end
