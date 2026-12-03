module ProvidersOnboardingFormRequestsHelper
  def given_i_am_authenticated
    sign_in_system_test(user:)
  end

  def when_i_navigate_to_the_providers_onboarding_form_requests_page
    visit support_root_path
    click_link "Onboarding"
  end

  def when_i_visit_the_providers_onboarding_form_requests_page
    visit support_providers_onboarding_form_requests_path
  end
  alias_method :then_i_am_on_the_providers_onboarding_form_requests_page, :when_i_visit_the_providers_onboarding_form_requests_page

  def then_i_see_providers_onboarding_form_requests_table
    expect(page).to have_content("Onboard a provider")
    expect(page).to have_content("Form name")
    expect(page).to have_content("Status")
    expect(page).to have_content("Created at")
  end

  def then_i_see_recent_providers_onboarding_form_requests_entries
    ProvidersOnboardingFormRequest.order(created_at: :desc).limit(10).each do |request|
      expect(page).to have_content(request.form_name)
      expect(page).to have_content(request.support_agent.present? ? request.support_agent.name : "Unassigned")
      expect(page).to have_content(request.status_label)
      expect(page).to have_content(request.created_at.strftime("%-d %B %Y"))
    end
  end

  def then_i_see_backlink_to_support_homepage
    expect(page).to have_link("Back", href: support_root_path)
  end

  def then_i_am_on_the_support_homepage
    expect(page).to have_current_path(support_recruitment_cycle_providers_path(Find::CycleTimetable.current_year))
  end

  def then_i_see_first_page_of_requests_with_pagination
    expect(page).to have_css("table tbody tr", count: 10)
    expect(page).to have_link("Next")
  end

  def then_i_see_second_page_of_requests_with_pagination
    expect(page).to have_css("table tbody tr", count: 8)
    expect(page).to have_link("Previous")
  end

  def then_i_see_the_generate_onboarding_form_button
    expect(page).to have_link("Create an onboarding request", href: new_support_providers_onboarding_form_request_path)
    expect(page).to have_css(".govuk-button", text: "Create an onboarding request")
  end

  def when_i_click_to_generate_a_new_onboarding_form
    click_link_or_button "Create an onboarding request"
  end

  def then_i_am_on_new_onboarding_form_request_page
    expect(page).to have_current_path(new_support_providers_onboarding_form_request_path)
  end

  def then_i_am_on_providers_onboarding_form_requests_listing_page
    expect(page).to have_current_path(support_providers_onboarding_form_requests_path)
  end

  def then_i_am_on_the_provider_onboarding_details_page(request)
    expect(page).to have_current_path(
      support_providers_onboarding_form_request_path(request),
    )
  end

  def then_i_see_fields_on_new_onboarding_form_request_page
    expect(page).to have_current_path(new_support_providers_onboarding_form_request_path)
    expect(page).to have_content("Create an onboarding request")
    expect(page).to have_field("Form name")
    expect(page).to have_field("Support agent (optional)")
    expect(page).to have_field("Zendesk link (optional)")
  end

  def then_i_click_back_button
    click_link_or_button "Back"
  end

  def then_i_click_submit_button
    click_link_or_button "Submit"
  end

  def then_i_click_cancel
    click_link "Cancel"
  end

  def then_i_see_validation_error_message_for_missing_form_name
    expect(page).to have_content("There is a problem")
    expect(page).to have_content("Enter a name for the onboarding form. This is for internal reference only.")
    expect(page).to have_css(".govuk-error-summary")
  end

  def then_last_request_has_valid_uuid
    expect(ProvidersOnboardingFormRequest.last.form_link).to match(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/)
  end

  def then_i_see_success_message_with_form_link(form_name:)
    expect(page).to have_content("Onboarding form generated successfully for #{form_name}")
  end

  def then_see_the_page_heading_with_status(onboarding_request)
    expect(page).to have_content("Provider details for #{onboarding_request.form_name}")
    expect(page).to have_content(onboarding_request.form_name)
    expect(page).to have_content(onboarding_request.status_label)
  end

  def then_i_see_form_name_and_link(request)
    expect(page).to have_content(request.form_name)
    expect(page).to have_link(
      "View provider form",
      href: publish_provider_onboarding_path(request.uuid),
    )
  end

  def then_i_expect_support_agent_and_zendesk_link_to_be_blank
    expect(ProvidersOnboardingFormRequest.last.support_agent).to be_blank
    expect(ProvidersOnboardingFormRequest.last.zendesk_link).to be_blank
  end

  def then_i_expect_zendesk_link_to_be_blank
    expect(ProvidersOnboardingFormRequest.last.zendesk_link).to be_blank
  end

  def then_i_expect_support_agent_to_be_blank
    expect(ProvidersOnboardingFormRequest.last.support_agent).to be_blank
  end

  def then_i_do_not_see_non_admin_user_in_support_agent_dropdown(non_admin_user)
    expect(page).not_to have_select(
      "Support agent (optional)",
      with_options: [non_admin_user.email],
    )
  end

  def when_i_visit_the_show_page_for(onboarding_request)
    visit support_providers_onboarding_form_request_path(onboarding_request)
  end

  def then_i_am_on_the_show_page_for(onboarding_request)
    expect(page).to have_current_path(support_providers_onboarding_form_request_path(onboarding_request))
  end

  def then_i_see_all_provider_details_for(onboarding_request)
    # Page heading
    expect(page).to have_content("Provider details")
    expect(page).to have_content(onboarding_request.form_name)
    # Onboadring details
    expect(page).to have_content("Form link")
    expect(page).to have_content("Zendesk link")
    # Organisation details
    expect(page).to have_content("Provider name")
    expect(page).to have_content(onboarding_request.provider_name)
    expect(page).to have_link("Change", href: support_onboarding_change_path(onboarding_request, "providers-onboarding-form-request-provider-name-field"))
    expect(page).to have_content("UK provider reference number (UKPRN)")
    expect(page).to have_content(onboarding_request.ukprn)
    expect(page).to have_link("Change", href: support_onboarding_change_path(onboarding_request, "providers-onboarding-form-request-ukprn-field"))
    expect(page).to have_content("Is the organisation an accredited provider?")
    expect(page).to have_content(onboarding_request.accredited_provider ? "Yes" : "No")
    expect(page).to have_link("Change", href: support_onboarding_change_path(onboarding_request, "providers-onboarding-form-request-accredited-provider-field-error"))
    expect(page).to have_content("Provider type")
    expect(page).to have_content(onboarding_request.provider_type_label)
    expect(page).to have_link(
      "Change",
      href: support_onboarding_change_path(onboarding_request, "providers-onboarding-form-request-provider-type-field"),
    )
    if onboarding_request.accredited_provider?
      expect(page).to have_content("Accredited provider number")
      accredited_provider_number_path = support_onboarding_change_path(onboarding_request, "providers-onboarding-form-request-accredited-provider-number-field")
      if onboarding_request.accredited_provider_number.present?
        expect(page).to have_content(onboarding_request.accredited_provider_number)
        expect(page).to have_link("Change", href: accredited_provider_number_path)
      else
        expect(page).to have_css(
          ".govuk-inset-text.app-inset-text--narrow-border.app-inset-text--important",
          text: "Enter accredited provider number",
        )
        expect(page).to have_link("Enter accredited provider number", href: accredited_provider_number_path)
      end
    end
    if onboarding_request.lead_school?
      expect(page).to have_content("Unique reference number (URN)")
      expect(page).to have_content(onboarding_request.urn)
      expect(page).to have_link("Change", href: support_onboarding_change_path(onboarding_request, "providers-onboarding-form-request-urn-field"))
    end
    # Contact details
    expect(page).to have_content("Contact email address")
    expect(page).to have_content(onboarding_request.contact_email_address)
    expect(page).to have_content("Telephone")
    expect(page).to have_content(onboarding_request.telephone)
    expect(page).to have_content("Website")
    expect(page).to have_content(onboarding_request.website)
    # Address (check each line separately for multi-line rendering)
    expect(page).to have_content(onboarding_request.address_line_1)
    expect(page).to have_content(onboarding_request.address_line_2)
    expect(page).to have_content(onboarding_request.town_or_city)
    expect(page).to have_content(onboarding_request.postcode)
    # User details
    expect(page).to have_content("Email address")
    expect(page).to have_content(onboarding_request.email_address)
    expect(page).to have_content("First name")
    expect(page).to have_content(onboarding_request.first_name)
    expect(page).to have_content("Last name")
    expect(page).to have_content(onboarding_request.last_name)
  end

  def then_i_see_action_buttons_and_cancel_link
    expect(page).to have_content(
      "Click Onboard provider to approve the request, create an account for this provider on Publish, and generate a unique provider code. The person who submitted the onboarding form will be added as a user of the provider.",
    )
    expect(page).to have_content(
      "Click Reject provider to reject the request. The request will be marked as rejected in the onboarding table and you will not be able to onboard the provider.",
    )
    expect(page).to have_css("p strong", exact_text: "Onboard provider")
    expect(page).to have_css("p strong", exact_text: "Reject provider")
    expect(page).to have_button("Onboard provider", class: "govuk-button")
    expect(page).to have_button(
      "Reject provider",
      class: "govuk-link app-link--destructive app-button-link",
    )
    expect(page).to have_link("Cancel", href: support_providers_onboarding_form_requests_path)
  end

  def then_i_do_not_see_onboard_or_reject_actions
    expect(page).not_to have_link("Change")
    expect(page).not_to have_link("Enter accredited provider number")
    expect(page).not_to have_button("Onboard provider")
    expect(page).not_to have_button("Reject provider")
    expect(page).not_to have_content("Click Onboard provider to approve the request")
    expect(page).not_to have_content("Click Reject provider to reject the request")
    expect(page).not_to have_link("Cancel", href: support_providers_onboarding_form_requests_path)
  end

  def support_onboarding_change_path(onboarding_request, anchor)
    publish_provider_onboarding_path(onboarding_request.uuid, return_to: "support", anchor:)
  end

  def when_i_click_onboard_provider
    click_button "Onboard provider"
  end

  def when_i_click_reject
    click_button "Reject provider"
  end

  def then_status_should_be(updated_status, onboarding_request)
    within("tr", text: onboarding_request.form_name) do
      expect(page).to have_content(updated_status)
    end
  end

  def then_i_am_on_the_new_provider_organisation_page(onboarding_request)
    provider = provider_created_for(onboarding_request)

    expect(page).to have_current_path(
      support_recruitment_cycle_provider_path(provider.recruitment_cycle_year, provider),
    )
  end

  def then_i_see_the_onboarded_success_banner(onboarding_request)
    provider = provider_created_for(onboarding_request)

    expect(page).to have_css(".govuk-notification-banner__heading", exact_text: "#{provider.provider_name} onboarded")
  end

  def then_the_accredited_provider_is_created(onboarding_request)
    provider = provider_created_for(onboarding_request)

    expect(provider).to have_attributes(
      provider_type: onboarding_request.provider_type,
      accredited: true,
      accredited_provider_number: onboarding_request.accredited_provider_number.to_i,
    )
    expect(onboarding_request.reload).to be_onboarded
    expect(onboarding_request.provider).to eq(provider)
  end

  def then_the_provider_and_first_user_are_created(onboarding_request)
    provider = provider_created_for(onboarding_request)

    expect(provider.provider_code).to match(Support::AddProviderWizard::Steps::ProviderDetails::PROVIDER_CODE_FORMAT)
    expect(provider).to be_lead_school
    expect(provider.email).to eq(onboarding_request.contact_email_address)
    expect(provider.users.find_by(email: onboarding_request.email_address.downcase)).to have_attributes(
      first_name: onboarding_request.first_name,
      last_name: onboarding_request.last_name,
    )
    expect(onboarding_request.reload).to be_onboarded
    expect(onboarding_request.provider).to eq(provider)
  end

  def then_i_see_the_onboarding_error(message)
    expect(page).to have_content("There is a problem")
    expect(page).to have_content(message)
  end

  def then_only_one_provider_exists_for(onboarding_request)
    expect(Provider.where(provider_name: onboarding_request.provider_name).count).to eq(1)
    expect(onboarding_request.reload).to be_onboarded
  end

  def then_the_request_has_not_created_a_provider(onboarding_request)
    expect(Provider.find_by(provider_name: onboarding_request.provider_name)).to be_nil
    expect(onboarding_request.reload).to be_submitted
  end

  def provider_created_for(onboarding_request)
    Provider.find_by!(provider_name: onboarding_request.provider_name)
  end
end
