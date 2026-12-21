# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Updating fees and financial support across courses", :js, service: :publish, travel: mid_cycle(2027) do
  let(:user) { create(:user, :with_provider) }
  let(:provider) { user.providers.first }
  let(:course) do
    create(:course, :secondary, provider:, name: "Geography", course_code: "2DH8",
                                fee_uk_eu: 9250, fee_international: 12_000, fee_schedule: "Termly", additional_fees: nil,
                                financial_support: "Travel bursary", enrichments: [build(:course_enrichment, :published)])
  end
  let!(:other) do
    create(:course, :secondary, provider:, name: "History", course_code: "2J48", fee_uk_eu: 9000,
                                fee_international: 15_000, can_sponsor_student_visa: true, fee_details: "Legacy details",
                                additional_fees: "Books", financial_support: "Childcare", fee_schedule: "Monthly")
  end

  before do
    given_i_am_authenticated(user:)
    visit fields_fees_and_financial_support_publish_provider_recruitment_cycle_course_path(
      provider.provider_code, course.recruitment_cycle_year, course.course_code
    )
  end

  scenario "validates both pages and reviews the live change before saving only this course" do
    fill_in "Fee for UK citizens", with: ""
    continue_to_options
    expect(page).to have_content("Enter fee for UK citizens")
    fill_in "Fee for UK citizens", with: "9750"
    continue_to_options

    expect(page).to have_css("h1", text: "Updating fees and financial support")
    expect(page).to have_css("legend", text: "What courses do you want to apply this change to?")
    expect(page).to have_css(".govuk-radios__item", count: 4)
    expect(page).to have_css(".govuk-hint[class~='govuk-!-font-size-16']", text: "Fee-paying, QTS with PGCE, full time")
    expect(page).to have_css(".govuk-radios__item + .govuk-radios__divider", text: "or")
    expect(page).to have_no_checked_field(visible: :all)
    expect(page).to have_field("All QTS with PGCE fee-paying courses", visible: :all)
    expect(page).to have_field("All full time fee-paying courses", visible: :all)
    continue_to_review
    expect(page).to have_css(".govuk-error-summary", text: "Select what courses you want to apply this change to")

    choose "Only this course - Geography (2DH8)"
    continue_to_review
    expect(page).to have_content("Changes to courses published on Find will go live immediately.")
    expect(page).to have_content("£9,750")
    expect(page).to have_no_content("History (2J48)")
    expect(course.reload.fee_uk_eu).to eq(9250)
    click_button "Update fees and financial support on 1 course"
    expect(page).to have_content("Fees and financial support updated")
    expect(page).to have_content("£9,750")
    expect(other.reload.fee_uk_eu).to eq(9000)

    visit find_course_url(provider.provider_code, course.course_code)
    expect(page).to have_content("£9,750")
  end

  scenario "Back preserves answers and cancelling the review discards them" do
    fill_in "Fee for UK citizens", with: "9600"
    continue_to_options
    choose "All full time fee-paying courses"
    continue_to_review
    click_link "Back"
    expect(page).to have_checked_field("All full time fee-paying courses", visible: :all)
    click_link "Back"
    expect(page).to have_field("Fee for UK citizens", with: "9600")
    fill_in "Fee for UK citizens", with: "9700"
    continue_to_options
    choose "All fee-paying courses"
    continue_to_review
    expect(page).to have_content("£9,700")
    click_button "Cancel"
    expect(page).to have_content("£9,250")
    expect(course.reload.fee_uk_eu).to eq(9250)
    expect(other.reload.fee_uk_eu).to eq(9000)
  end

  scenario "applies just the changes shown, including an explicit clear" do
    fill_in "Fee for UK citizens", with: "9750"
    fill_in "When are the fees due?", with: ""
    fill_in "Are there any additional fees or costs?", with: " "
    fill_in "Does your organisation offer any financial support?", with: "Travel bursary \n"
    continue_to_options
    choose "All fee-paying courses"
    continue_to_review
    expect(page).to have_content("This information will be removed")
    expect(page).to have_content("History (2J48)")
    expect(page).to have_content("Geography (2DH8)")
    expect(page).to have_no_content("Travel bursary")
    expect(other.reload.fee_uk_eu).to eq(9000)

    click_button "Update fees and financial support on 2 courses"
    expect(page).to have_content("Fees and financial support updated on 2 courses")
    expect(course.reload.fee_uk_eu).to eq(9750)
    expect(course.fee_schedule).to be_blank
    expect(other.reload).to have_attributes(fee_uk_eu: 9750, fee_international: 15_000, fee_details: "Legacy details",
                                            additional_fees: "Books", financial_support: "Childcare", fee_schedule: be_blank)

    visit publish_provider_recruitment_cycle_course_path(provider.provider_code, other.recruitment_cycle_year, other.course_code)
    expect(page).to have_content("£9,750")
    expect(page).to have_content("£15,000")
    expect(page).to have_content("Childcare")
    visit find_course_url(provider.provider_code, course.course_code)
    expect(page).to have_content("£9,750")
    expect(page).to have_content("Travel bursary")
  end

  scenario "explains why a non-UK fee cannot be cleared for a course that sponsors visas" do
    fill_in "Fee for non-UK citizens", with: ""
    continue_to_options
    choose "All fee-paying courses"
    continue_to_review
    expect(page).to have_title(/Error: Check your changes/)
    expect(page).to have_css(".govuk-error-summary a", text: "History (2J48) – Enter fee for non-UK citizens")
    expect(page).to have_no_button("Update fees and financial support on 2 courses")
    within(".govuk-error-summary") { click_link "History (2J48) – Enter fee for non-UK citizens" }
    expect(page).to have_css("a:focus", text: "Change which courses to update")
    click_link "Change which courses to update"
    choose "Only this course - Geography (2DH8)"
    continue_to_review
    click_button "Update fees and financial support on 1 course"
    expect(page).to have_content("Fees and financial support updated")
    expect(course.reload.fee_international).to be_nil
    expect(other.reload.fee_international).to eq(15_000)
  end

  scenario "lists all affected courses and lets the editor fix the fees without losing their changes" do
    create(:course, :secondary, provider:, name: "Maths", course_code: "9TY3", fee_international: 13_000, can_sponsor_student_visa: true)
    fill_in "Fee for UK citizens", with: "9750"
    fill_in "Fee for non-UK citizens", with: ""
    continue_to_options
    choose "All fee-paying courses"
    continue_to_review
    expect(page).to have_css(".govuk-error-summary:focus", text: "You cannot apply this change to 2 courses")
    expect(page).to have_content("History (2J48) – Enter fee for non-UK citizens")
    expect(page).to have_content("Maths (9TY3) – Enter fee for non-UK citizens")
    click_link "Change fees and financial support"
    expect(page).to have_field("Fee for UK citizens", with: "9750")
    expect(page).to have_field("Fee for non-UK citizens", with: "")
    click_button "Cancel"
    expect(page).to have_content("£9,250")
    expect(other.reload.fee_international).to eq(15_000)
  end

  scenario "updates support on an incomplete draft and exits cleanly on browser Back after confirmation" do
    other.update!(fee_uk_eu: nil, fee_international: nil)
    fill_in "Does your organisation offer any financial support?", with: "Help with travel"
    continue_to_options
    choose "All fee-paying courses"
    continue_to_review
    expect(page).to have_content("Help with travel")
    click_button "Update fees and financial support on 2 courses"
    expect(page).to have_content("Fees and financial support updated on 2 courses")
    expect(other.reload).to have_attributes(fee_uk_eu: nil, fee_international: nil, financial_support: "Help with travel")
    saved_at = course.reload.changed_at
    page.go_back
    expect(page).to have_current_path(publish_provider_recruitment_cycle_course_path(provider.provider_code, course.recruitment_cycle_year, course.course_code))
    expect(page).to have_no_content("This edit has expired")
    expect(course.reload.changed_at).to eq(saved_at)
    visit find_course_url(provider.provider_code, course.course_code)
    expect(page).to have_content("Help with travel")
  end

  def continue_to_options
    click_button "Continue to choose which courses to apply this change to"
  end

  def continue_to_review
    click_button "Continue to view the courses that will be updated"
  end
end
