# frozen_string_literal: true

module Publish
  module Courses
    module Fields
      class FeesAndFinancialSupportController < BaseController
        include Publish::FeeUpdate

        before_action :prepare_edit

        def edit
          @fees_and_financial_support_form = Publish::Fields::FeesAndFinancialSupportForm.new(
            course.object, params: @wizard.answers.fetch(:fees, {})
          )
          @copied_fields = copy_content_check(::Courses::Copy::FEES_AND_FINANCIAL_SUPPORT_FIELDS)
          @copied_fields_values = copied_fields_values if @copied_fields.present?
          @fees_and_financial_support_form.valid? if show_errors_on_publish?
        end

        def update
          return restart_edit unless params[:source_token] == @wizard.source_token

          @fees_and_financial_support_form = Publish::Fields::FeesAndFinancialSupportForm.new(
            course.object, params: fees_and_financial_support_params
          )
          if @fees_and_financial_support_form.invalid?
            fetch_course_list_to_copy_from
            return render :edit, status: :unprocessable_content
          end

          @wizard.store_edit(@fees_and_financial_support_form, goto_preview: @goto_preview)
          redirect_to @wizard.current_step_path
        end

      private

        def prepare_edit
          @render_fees = true
          form_key = :publish_fields_fees_and_financial_support_form
          @goto_preview = helpers.goto_preview?(param_form_key: form_key, params:)
          @back_path = helpers.back_link_path(
            param_form_key: form_key, params:, provider_code: provider.provider_code,
            recruitment_cycle_year: recruitment_cycle.year, course_code: course.course_code
          )
        end

        def fees_and_financial_support_params
          params.expect(publish_fields_fees_and_financial_support_form: [*Publish::Fields::FeesAndFinancialSupportForm::FIELDS])
        end
      end
    end
  end
end
