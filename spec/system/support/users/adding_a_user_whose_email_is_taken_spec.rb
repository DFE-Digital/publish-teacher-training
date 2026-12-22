# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Adding a user whose email is taken after check answers" do
  scenario "The details page shows the error, and the user is added with a new email" do
    given_i_am_authenticated(user: create(:user, :admin))
    when_i_start_adding_a_user
    and_i_fill_in_the_details
    and_another_user_takes_the_email
    and_i_click_add_user
    then_i_see_the_email_error_on_the_details_page

    when_i_change_the_email_to("luke.skywalker@jedi.com")
    and_i_click_continue
    then_i_see_check_answers_with_email("luke.skywalker@jedi.com")

    when_i_click_add_user
    then_the_user_is_added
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

  def and_another_user_takes_the_email
    create(:user, email: "lukeskywalker@jedi.com")
  end

  def when_i_click_add_user
    click_button "Add user"
  end
  alias_method :and_i_click_add_user, :when_i_click_add_user

  def then_i_see_the_email_error_on_the_details_page
    expect(page).to have_content("There is a problem")
    expect(page).to have_link("A user with this email address already exists")
    expect(page).to have_field("Email address", with: "lukeskywalker@jedi.com")
  end

  def when_i_change_the_email_to(email)
    fill_in "Email address", with: email
  end

  def and_i_click_continue
    click_button "Continue"
  end

  def then_i_see_check_answers_with_email(email)
    expect(page).to have_content("Check your answers")
    expect(page).to have_content(email)
  end

  def then_the_user_is_added
    expect(page).to have_content("User added")
  end
end
