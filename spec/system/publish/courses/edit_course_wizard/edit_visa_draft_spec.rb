# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Editing a draft course's visa sponsorship with the course wizard", type: :system do
  around do |example|
    previous = Settings.features.course_edit_wizard
    Settings.features.course_edit_wizard = true
    example.run
  ensure
    Settings.features.course_edit_wizard = previous
  end

  before do
    given_i_am_authenticated(user: create(:user, providers: [create(:provider)]))
  end

  scenario "sponsoring skilled worker visas saves with no confirm page" do
    given_a_course_exists(funding: "salary", can_sponsor_skilled_worker_visa: false, accrediting_provider: provider)
    when_i_visit_the_course_details_page
    and_i_click_change_skilled_worker_visas
    and_i_choose_and_continue "Yes"
    and_i_choose_and_continue "No"

    then_i_am_on_the_course_details_page
    and_i_see "Visa sponsorship updated"
    and_the_course_sponsors_skilled_worker_visas
  end

  scenario "a teacher degree apprenticeship can sponsor skilled worker visas" do
    given_a_course_exists(:with_teacher_degree_apprenticeship, :can_not_sponsor_visa, accrediting_provider: provider)
    when_i_visit_the_course_details_page
    and_i_click_change_skilled_worker_visas
    and_i_choose_and_continue "Yes"
    and_i_choose_and_continue "No"

    then_i_am_on_the_course_details_page
    and_i_see "Visa sponsorship updated"
    and_the_course_sponsors_skilled_worker_visas
  end

private

  def when_i_visit_the_course_details_page
    visit course_details_path
  end

  def and_i_click_change_skilled_worker_visas
    click_on "Change can sponsor skilled_worker visa"
  end

  def and_i_choose_and_continue(label)
    choose label
    click_on "Continue"
  end

  def then_i_am_on_the_course_details_page
    expect(page).to have_current_path(course_details_path)
  end

  def and_i_see(text)
    expect(page).to have_content(text)
  end

  def and_the_course_sponsors_skilled_worker_visas
    expect(course.reload.can_sponsor_skilled_worker_visa).to be(true)
  end

  def course_details_path
    details_publish_provider_recruitment_cycle_course_path(provider.provider_code, provider.recruitment_cycle_year, course.course_code)
  end

  def provider
    @current_user.providers.first
  end
end
