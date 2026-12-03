# frozen_string_literal: true

module PageObjects
  module Publish
    class UsersIndex < PageObjects::Base
      set_url "/publish/organisations/{provider_code}/{recruitment_cycle_year}/users"

      element :add_user, ".govuk-button", text: "Add a user"
    end
  end
end
