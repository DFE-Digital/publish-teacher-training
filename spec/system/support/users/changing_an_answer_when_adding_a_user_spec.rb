# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Changing an answer when adding a user" do
  scenario "Continue after a change returns to check answers with the new answer" do
    given_i_am_authenticated(user: create(:user, :admin))
    when_i_start_adding_a_user
    and_i_fill_in_the_details
    then_i_see_check_answers_with_first_name("Luke")

    when_i_click_change
    and_i_change_the_first_name_to("Leia")
    and_i_click_continue
    then_i_see_check_answers_with_first_name("Leia")
  end

  def when_i_start_adding_a_user
    visit support_recruitment_cycle_users_path(Find::CycleTimetable.current_year)
    click_link "Add a user"
  end

  def and_i_fill_in_the_details
    fill_in "First name", with: "Luke"
    fill_in "Last name", with: "Skywalker"
    fill_in "Email address", with: "lukeskywalker@jedi.com"
    click_button "Continue"
  end

  def when_i_click_change
    click_link "Change", match: :first
  end

  def and_i_change_the_first_name_to(first_name)
    fill_in "First name", with: first_name
  end

  def and_i_click_continue
    click_button "Continue"
  end

  def then_i_see_check_answers_with_first_name(first_name)
    expect(page).to have_content("Check your answers")
    expect(page).to have_content(first_name)
  end
end
