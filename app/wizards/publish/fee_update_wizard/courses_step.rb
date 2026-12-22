# frozen_string_literal: true

module Publish
  class FeeUpdateWizard
    class CoursesStep
      include DfE::Wizard::Step

      OPTIONS = %w[only_this_course qualification study_mode all].freeze

      attribute :scope, :string
      validates :scope, inclusion: { in: OPTIONS, message: ->(*) { I18n.t("publish.fees.select_courses") } }
      validate :change_to_apply

      def self.permitted_params = [:scope]
      def bulk_options = OPTIONS.drop(1)

      def label(option = scope)
        key = case option
              when "qualification" then "qualification.#{course.qualification}"
              when "study_mode" then "study_mode.#{course.study_mode}"
              else option
              end
        I18n.t("publish.fees.scopes.#{key}", course: course.name_and_code)
      end

      def hint
        [
          I18n.t("publish.courses.course_table.funding.#{course.funding}"),
          course.qualifications_summary,
          course.study_mode_description,
        ].join(", ")
      end

      def only_this_course?
        scope == "only_this_course"
      end

      # The list filters combine some qualifications and study modes. Here
      # each label names just one, including the combined study mode.
      def matching_courses
        courses = course.provider.courses.fee
        case scope
        when "only_this_course" then courses.where(id: course.id)
        when "qualification" then courses.where(qualification: course.qualification)
        when "study_mode" then courses.where(study_mode: course.study_mode)
        when "all" then courses
        else courses.none
        end
      end

    private

      delegate :course, to: :wizard

      def change_to_apply
        return unless OPTIONS.include?(scope) && !only_this_course? && wizard.answers[:changes].empty?

        errors.add(:scope, I18n.t("publish.fees.no_changes"))
      end
    end
  end
end
