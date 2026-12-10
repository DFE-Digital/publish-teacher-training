# frozen_string_literal: true

module Shared
  module Courses
    module FinancialSupport
      module FeesAndFinancialSupportComponent
        class View < ViewComponent::Base
          include MarkdownHelper

          attr_reader :course

          delegate :salaried?,
                   :has_fees?,
                   :financial_support, to: :course

          delegate :bursary_only?,
                   :has_scholarship_and_bursary?, to: :incentive_view

          def initialize(course)
            super()
            @course = course
          end

          def incentive_view
            @incentive_view ||= CourseIncentive::View.new(CourseIncentive.new(course))
          end
        end
      end
    end
  end
end
