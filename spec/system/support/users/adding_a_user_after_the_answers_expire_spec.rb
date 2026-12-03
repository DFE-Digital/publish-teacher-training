# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Adding a user after the answers expire" do
  scenario "Add user on check answers goes to the users list with a message to start again" do
    given_i_am_authenticated(user: create(:user, :admin))
    when_i_start_adding_a_user
    and_i_fill_in_the_details
    and_the_answers_expire
    and_i_click_add_user
    then_i_see_the_users_list_with_the_expired_message
    and_the_user_is_not_added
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

  def and_the_answers_expire
    Rails.cache.clear
  end

  def and_i_click_add_user
    click_button "Add user"
  end

  def then_i_see_the_users_list_with_the_expired_message
    expect(page).to have_content("Your answers were deleted because you did not continue for 24 hours. Start again.")
    expect(page).to have_link("Add a user")
  end

  def and_the_user_is_not_added
    expect(User.find_by(email: "lukeskywalker@jedi.com")).to be_nil
  end
end
