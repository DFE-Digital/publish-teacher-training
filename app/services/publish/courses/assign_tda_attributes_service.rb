# frozen_string_literal: true

module Publish
  module Courses
    class AssignTdaAttributesService
      def initialize(course)
        @course = course
      end

      def call
        @course.assign_attributes(
          degree_type: "undergraduate",
          funding: "apprenticeship",
          study_mode: "full_time",
          program_type: "teacher_degree_apprenticeship",
          can_sponsor_student_visa: false,
          degree_grade: "not_required",
          additional_degree_subject_requirements: false,
          degree_subject_requirements: nil,
          fee_details: nil,
          fee_international: nil,
          fee_uk_eu: nil,
        )

        @course.enrichments.find_or_initialize_draft if @course.enrichments.blank?
      end
    end
  end
end
