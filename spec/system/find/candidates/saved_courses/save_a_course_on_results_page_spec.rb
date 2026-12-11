require "rails_helper"

RSpec.describe "Saving a course on the results page", :js, service: :find do
  before do
    FeatureFlag.activate(:candidate_accounts)
    CandidateAuthHelper.mock_auth
    given_a_published_course_exists
  end

  scenario "A signed-in candidate can save a course" do
    when_i_sign_in_as_a_candidate
    when_i_visit_the_results_page

    when_i_save_the_course

    then_the_course_is_saved
    and_screen_readers_are_told("Saved")
  end

  scenario "Screen readers hear the save button once, with the course it saves" do
    when_i_sign_in_as_a_candidate
    when_i_visit_the_results_page
    then_screen_readers_hear_a_button("Save Art and design (SEND) (F314) at York university")

    when_i_save_the_course
    then_the_course_is_saved
    then_screen_readers_hear_a_button("Saved Art and design (SEND) (F314) at York university")
  end

  scenario "Screen readers hear the sign in to save button once, with its course" do
    when_i_visit_a_course_without_signing_in

    then_screen_readers_hear_a_button("Sign in to save this course Art and design (SEND) (F314) at York university")
  end

  scenario "The save link sits at the bottom of the course card" do
    when_i_visit_a_course_without_signing_in

    then_the_save_link_is_below_the_course_information
  end

  scenario "A signed-in candidate is told to try again when saving fails" do
    given_saving_fails
    when_i_sign_in_as_a_candidate
    when_i_visit_the_results_page

    when_i_save_the_course

    then_i_am_told_to_try_again
    and_screen_readers_are_told("Something went wrong, try again")
  end

  scenario "An unauthenticated visitor is prompted to sign in when trying to save a course" do
    when_i_visit_a_course_without_signing_in
    when_i_visit_the_results_page

    when_i_save_the_course_as_an_unauthenticated_visitor
    then_i_am_redirected_to_sign_in_page_from_results
    when_i_continue_sign_in
    then_i_am_back_on_results_page
    then_the_course_is_saved
  end

  scenario "An unauthenticated visitor is redirected safely when the course no longer exists after sign in" do
    when_i_visit_a_course_without_signing_in
    when_i_visit_the_results_page

    when_i_save_the_course_as_an_unauthenticated_visitor
    then_i_am_redirected_to_sign_in_page_from_results

    @course.destroy!

    when_i_continue_sign_in

    then_i_am_redirected_to_find_root
    then_i_see_failed_to_save_course
  end

  scenario "An unauthenticated visitor sees an error if saving the course fails" do
    allow(Find::SaveCourseService).to receive(:call).and_return(nil)

    when_i_visit_a_course_without_signing_in
    when_i_visit_the_results_page

    when_i_save_the_course_as_an_unauthenticated_visitor
    then_i_am_redirected_to_sign_in_page_from_results
    when_i_continue_sign_in

    then_i_am_back_on_results_page
    then_i_see_failed_to_save_course
    then_i_do_not_see_course_saved
  end

  scenario "Saving a course is idempotent when it is already saved" do
    candidate = create(:find_developer_candidate)
    create(:saved_course, candidate:, course: @course)

    when_i_visit_a_course_without_signing_in
    when_i_visit_the_results_page

    when_i_save_the_course_as_an_unauthenticated_visitor
    then_i_am_redirected_to_sign_in_page_from_results
    when_i_continue_sign_in

    then_i_am_back_on_results_page
    then_the_course_is_saved
    then_the_course_is_saved_once_for(candidate:, course: @course)
  end

  scenario "Saving a course fires the saved course analytics event" do
    analytics_event = instance_double(Find::Analytics::SavedCourseEvent)
    allow(analytics_event).to receive(:send_event)
    allow(Find::Analytics::SavedCourseEvent).to receive(:new).and_return(analytics_event)

    when_i_visit_a_course_without_signing_in
    when_i_visit_the_results_page

    when_i_save_the_course_as_an_unauthenticated_visitor
    then_i_am_redirected_to_sign_in_page_from_results
    when_i_continue_sign_in

    then_i_am_back_on_results_page
    then_the_course_is_saved
    then_saved_course_analytics_event_is_sent(analytics_event)
  end

  def when_i_sign_in_as_a_candidate
    visit "/"
    click_link_or_button "Sign in"
    expect(page).to have_content("You have been successfully signed in.")
  end

  def when_i_visit_the_results_page
    visit find_results_path
  end

  def when_i_visit_a_course_without_signing_in
    visit "/"
    visit find_results_path
  end

  def then_the_save_link_is_below_the_course_information
    within(".course-summary-card") do
      expect(page).to have_no_css(".govuk-summary-card__title", text: "Sign in to save this course")

      card_content = page.find(".govuk-summary-card__content").text
      expect(card_content.index("QTS with PGCE, full time")).to be < card_content.index("Sign in to save this course")
    end
  end

  def given_saving_fails
    allow(Find::SaveCourseService).to receive(:call).and_raise(ActionController::InvalidAuthenticityToken)
  end

  def when_i_save_the_course
    click_link_or_button("Save Art and design (SEND) (F314) at York university")
  end

  def then_i_am_told_to_try_again
    within(".results-save-course-button__unstyled-button") do
      expect(page).to have_css(".save-course-button__text", text: "Something went wrong, try again")
    end
  end

  def when_i_save_the_course_as_an_unauthenticated_visitor
    expect(page).to have_content("Sign in to save this course")
    click_link_or_button("Sign in to save this course")
  end

  def then_the_course_is_saved
    within(".results-save-course-button__unstyled-button") do
      expect(page).to have_css(".save-course-button__text", text: "Saved")
    end
  end

  def and_screen_readers_are_told(message)
    within("[data-controller='save-course']") do
      expect(page).to have_css("[role='status'][aria-live='polite']", text: message, visible: :all)
    end
  end

  # The button's accessible name, as a screen reader announces it: the icon is
  # decorative, and hidden text names the course.
  def then_screen_readers_hear_a_button(name)
    count = page.driver.with_playwright_page do |playwright_page|
      playwright_page.get_by_role("button", name:, exact: true).count
    end

    expect(count).to eq(1)
  end

  def then_i_do_not_see_course_saved
    within(".results-save-course-button__unstyled-button") do
      expect(page).not_to have_css(".save-course-button__text", text: "Saved")
    end
  end

  def then_i_am_redirected_to_sign_in_page_from_results
    expect(page).to have_current_path(
      sign_in_find_candidate_saved_courses_path(course_id: @course.id),
    )
    expect(page).to have_content("Sign in to save this course")
  end

  def when_i_continue_sign_in
    click_link_or_button("Continue")
  end

  def then_i_am_back_on_results_page
    expect(page).to have_current_path(find_results_path)
  end

  def then_i_am_redirected_to_find_root
    expect(page).to have_current_path(find_root_path)
  end

  def then_i_see_failed_to_save_course
    expect(page).to have_content("Failed to save course")
  end

  def then_the_course_is_saved_once_for(candidate:, course:)
    expect(SavedCourse.where(candidate_id: candidate.id, course_id: course.id).count).to eq(1)
  end

  def then_saved_course_analytics_event_is_sent(analytics_event)
    expect(analytics_event).to have_received(:send_event).at_least(:once)
  end

  def given_a_published_course_exists
    @course = create(
      :course,
      :with_full_time_sites,
      :secondary,
      :with_special_education_needs,
      :published,
      :open,
      name: "Art and design (SEND)",
      course_code: "F314",
      provider: build(:provider, provider_name: "York university", provider_code: "RO1"),
      subjects: [find_or_create(:secondary_subject, :art_and_design)],
    )
  end
end
