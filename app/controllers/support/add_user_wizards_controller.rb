# frozen_string_literal: true

module Support
  class AddUserWizardsController < ApplicationController
    before_action :recruitment_cycle

    include BaseWizardController

  private

    # Support::ApplicationController already checks that the user is an admin.
    def authorize_wizard; end

    def wizard_class = AddUserWizard

    def wizard_context = { recruitment_cycle_year: params[:recruitment_cycle_year] }

    def wizard_success_message = t("support.users.checks.update.success")
  end
end
