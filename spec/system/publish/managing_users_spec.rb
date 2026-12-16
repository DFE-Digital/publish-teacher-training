# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Adding user to organisation as a provider user", travel: Find::CycleTimetable.mid_cycle do
  before do
    given_i_am_authenticated_as_a_provider_user
  end

  describe "Adding user to organisation" do
    scenario "With valid details" do
      given_i_visit_the_publish_users_index_page
      when_the_user_i_want_to_add_has_not_already_been_added
      and_i_click_add_user
      and_i_fill_in_first_name
      and_i_fill_in_last_name
      and_i_fill_in_email
      and_i_continue
      and_i_am_on_the_check_page
      then_the_user_should_not_be_in_the_database

      given_i_click_change_first_name
      when_i_enter_a_new_first_name
      and_i_continue
      and_i_confirm_adding_the_user
      then_i_should_see_the_users_name_and_email_listed
      and_the_user_should_be_added_to_the_database
    end

    scenario "With invalid details" do
      given_i_visit_the_publish_users_new_page
      and_i_continue

      then_it_should_display_the_correct_error_messages
    end

    scenario "With an email that already exists" do
      given_i_visit_the_publish_users_new_page
      and_i_fill_in_first_name
      and_i_fill_in_last_name
      and_i_fill_in_email_with_one_that_is_already_associated_with_the_provider
      when_i_continue
      then_i_see_the_validation_error_message
      and_i_am_still_on_the_same_page
    end
  end

  describe "Viewing a user in an organisation" do
    scenario "With an existing user" do
      given_i_visit_the_publish_users_index_page
      then_the_users_name_should_be_displayed
      and_the_users_name_should_not_be_a_link
    end
  end

  describe "Removing a user in an organisation" do
    scenario "With an existing user" do
      given_i_visit_the_publish_users_index_page
      when_i_click_remove_user_for_user_two
      then_i_am_asked_to_confirm_removing_user_two
      when_i_confirm
      then_the_user_should_be_deleted
      and_i_am_told_user_two_was_removed
    end

    scenario "Removing myself" do
      given_i_belong_to_another_provider
      given_i_visit_the_publish_users_index_page
      when_i_click_remove_user_for_myself
      then_i_am_asked_to_confirm_removing_myself
      when_i_confirm
      then_i_am_on_my_remaining_provider
      and_i_am_told_i_was_removed
    end

    scenario "Removing myself from my only organisation" do
      given_i_visit_the_publish_users_index_page
      when_i_click_remove_user_for_myself
      when_i_confirm
      then_i_am_told_i_belong_to_no_organisation
      and_i_am_told_i_was_removed
    end

    scenario "From the users list" do
      given_i_visit_the_publish_users_index_page
      when_i_click_remove_user_for_user_two
      then_i_am_taken_to_the_publish_users_delete_page
    end
  end

  describe "Viewing when a user last signed in" do
    scenario "With a user who has signed in" do
      given_i_visit_the_publish_users_index_page
      then_i_see_the_month_and_year_they_last_signed_in
    end

    scenario "With a user who has never signed in" do
      given_there_is_a_user_who_has_never_signed_in
      when_i_visit_the_publish_users_index_page
      then_i_see_that_they_have_never_signed_in
    end
  end

  def given_i_am_authenticated_as_a_provider_user
    @provider = create(:provider, provider_name: "Batman's Chocolate School")
    @user = create(:user, first_name: "Mr", last_name: "User", email: "mruser@fake.com", providers: [@provider])
    @user2 = create(:user, first_name: "Mr", last_name: "Cool", email: "mrcool@fake.com", providers: [@provider])
    @user2.update!(last_login_date_utc: Time.zone.local(2024, 10, 15, 9, 30))
    given_i_am_authenticated(user: @user)
  end

  def given_i_visit_the_publish_users_index_page
    publish_users_index_page.load(provider_code: @provider.provider_code)
  end

  alias_method :when_i_visit_the_publish_users_index_page, :given_i_visit_the_publish_users_index_page

  def when_the_user_i_want_to_add_has_not_already_been_added
    expect(publish_users_index_page).to have_no_text("willy.wonka@bat-school.com")
  end

  def and_i_click_add_user
    publish_users_index_page.add_user.click
  end

  def and_i_fill_in_first_name
    publish_users_new_page.first_name.set("Silly")
  end

  def and_i_fill_in_last_name
    publish_users_new_page.last_name.set("Wonka")
  end

  def and_i_fill_in_email
    publish_users_new_page.email.set("willy.wonka@bat-school.com")
  end

  def and_i_fill_in_email_with_one_that_is_already_associated_with_the_provider
    publish_users_new_page.email.set("mruser@fake.com")
  end

  def and_i_continue
    click_link_or_button "Continue"
  end

  alias_method :when_i_continue, :and_i_continue

  def and_i_am_on_the_check_page
    expect(publish_users_check_page).to be_displayed(provider_code: @provider.provider_code)
  end

  def then_the_user_should_not_be_in_the_database
    expect(Provider.find_by(provider_name: "Batman's Chocolate School").users.exists?(email: "willy.wonka@bat-school.com")).to be(false)
  end

  def given_i_click_change_first_name
    publish_users_check_page.change_first_name.click
  end

  def when_i_enter_a_new_first_name
    publish_users_new_page.first_name.set("Willy")
  end

  def and_i_confirm_adding_the_user
    publish_users_check_page.add_user.click
  end

  def then_i_should_see_the_users_name_and_email_listed
    expect(publish_users_check_page).to have_text("Willy Wonka")
    expect(publish_users_check_page).to have_text("willy.wonka@bat-school.com")
  end

  def and_the_user_should_be_added_to_the_database
    expect(Provider.find_by(provider_name: "Batman's Chocolate School").users.where(email: "willy.wonka@bat-school.com").blank?).to be(false)
  end

  def given_i_visit_the_publish_users_new_page
    publish_users_new_page.load(provider_code: @provider.provider_code)
  end

  def then_it_should_display_the_correct_error_messages
    expect(publish_users_new_page.error_summary).to have_text("Enter a first name")
    expect(publish_users_new_page.error_summary).to have_text("Enter a last name")
    expect(publish_users_new_page.error_summary).to have_text("Enter an email address")
  end

  def when_i_click_remove_user_for_user_two
    click_link_or_button "Remove user for #{@user2.full_name}"
  end

  def then_i_am_taken_to_the_publish_users_delete_page
    expect(publish_users_delete_page).to be_displayed(provider_code: @provider.provider_code, user_id: @user2.id)
  end

  def given_there_is_a_user_who_has_never_signed_in
    @user3 = create(:user, first_name: "Ms", last_name: "New", providers: [@provider])
  end

  def then_i_see_the_month_and_year_they_last_signed_in
    expect(page).to have_table(with_rows: [{ "Email" => @user2.email, "Last signed in" => "October 2024" }])
  end

  def then_i_see_that_they_have_never_signed_in
    expect(page).to have_table(with_rows: [{ "Email" => @user3.email, "Last signed in" => "Never signed in" }])
  end

  def then_the_users_name_should_be_displayed
    expect(publish_users_index_page).to have_text("Mr User")
  end

  def and_the_users_name_should_not_be_a_link
    expect(page).to have_css("td span.govuk-\\!-font-weight-bold", exact_text: "Mr User")
    expect(page).to have_no_css("td a", exact_text: "Mr User")
  end

  def and_i_confirm
    publish_users_delete_page.remove_user_button.click
  end

  alias_method :when_i_confirm, :and_i_confirm

  def then_the_user_should_be_deleted
    expect(publish_provider_users_page).to have_no_text @user2.email
  end

  def then_i_am_asked_to_confirm_removing_user_two
    expect(page).to have_css("h1", text: "Are you sure you want to remove Mr Cool from #{@provider.provider_name}?")
    expect(page).to have_text("Mr Cool will be sent an email to tell them you removed them from #{@provider.provider_name}.")
  end

  def and_i_am_told_user_two_was_removed
    expect(page).to have_text("Mr Cool has been removed from #{@provider.provider_name}.")
  end

  def given_i_belong_to_another_provider
    @other_provider = create(:provider, provider_name: "Robin's Toffee Academy", users: [@user])
  end

  def when_i_click_remove_user_for_myself
    click_link_or_button "Remove user for #{@user.full_name}"
  end

  def then_i_am_asked_to_confirm_removing_myself
    expect(page).to have_css("h1", text: "Are you sure you want to be removed from #{@provider.provider_name}?")
    expect(page).to have_text("You will no longer be able to add or publish courses for #{@provider.provider_name}.")
  end

  def then_i_am_on_my_remaining_provider
    expect(page).to have_current_path(%r{\A/publish/organisations/#{@other_provider.provider_code}})
  end

  def then_i_am_told_i_belong_to_no_organisation
    expect(page).to have_css("h1", text: "Tell us which organisation you’re part of")
  end

  def and_i_am_told_i_was_removed
    expect(page).to have_text("You have been removed from #{@provider.provider_name}.")
  end

  def then_i_see_the_validation_error_message
    expect(page).to have_css(".govuk-error-summary__body", text: "Email address already in use")
  end

  def and_i_am_still_on_the_same_page
    expect(publish_users_index_page).to be_displayed(provider_code: @provider.provider_code)
  end
end
