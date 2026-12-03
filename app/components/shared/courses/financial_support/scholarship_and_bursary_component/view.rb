# frozen_string_literal: true

module Shared
  module Courses
    module FinancialSupport
      module ScholarshipAndBursaryComponent
        class View < ViewComponent::Base
          attr_reader :incentive_view

          delegate :scholarship_amount,
                   :bursary_amount,
                   :has_early_career_payments?,
                   :scholarship_eligible_subjects?,
                   :scholarship_body,
                   :scholarship_url,
                   :degree_dependent?, to: :incentive_view
          alias_method :bursary_and_scholarship_eligible_subjects, :scholarship_eligible_subjects?

          def initialize(incentive_view)
            super()
            @incentive_view = incentive_view
          end

          def bursary_and_scholarship_amount_text
            key = degree_dependent? ? "bursary_up_to_and_scholarship_amount" : "bursary_and_scholarship_amount"
            t("find.financial_support.#{key}", scholarship_amount: number_to_currency(scholarship_amount), bursary_amount: number_to_currency(bursary_amount))
          end
        end
      end
    end
  end
end
