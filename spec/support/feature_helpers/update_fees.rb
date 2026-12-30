# frozen_string_literal: true

module FeatureHelpers
  module UpdateFees
    def and_i_confirm_fees_for_this_course
      choose(option: "only_this_course")
      click_button "Continue to view the courses that will be updated"
      click_button "Update fees and financial support on 1 course"
    end
  end
end
