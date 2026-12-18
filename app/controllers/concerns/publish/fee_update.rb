# frozen_string_literal: true

module Publish
  module FeeUpdate
    extend ActiveSupport::Concern

    included do
      before_action :load_fee_update
    end

  private

    def load_fee_update
      raise ActiveRecord::RecordNotFound unless course.fee_based? && !course.is_withdrawn?

      @wizard = FeeUpdateWizard.for(
        course: course.object,
        user: current_user,
        state_key: params[:state_key],
        current_step: request.path_parameters[:step],
        current_step_params: scope_params,
      )

      return unless params.key?(:state_key) && !@wizard.current_edit?

      restart_edit
    end

    def scope_params
      return {} unless request.patch? && request.path_parameters[:step] == "courses"

      { courses: { scope: params.permit(courses: [:scope]).dig(:courses, :scope) } }
    end

    def restart_edit
      flash[:warning] = t("publish.fees.expired")
      redirect_to fields_fees_and_financial_support_publish_provider_recruitment_cycle_course_path(
        provider.provider_code, recruitment_cycle.year, course.course_code
      )
    end

    def goto_preview?
      @wizard.answers[:goto_preview] == true
    end
  end
end
