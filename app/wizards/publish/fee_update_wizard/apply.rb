# frozen_string_literal: true

module Publish
  class FeeUpdateWizard
    class Apply
      def initialize(step:, **)
        @step = step
        @wizard = step.wizard
      end

      def execute
        ::Course.transaction do
          review = Review.new(wizard, for_update: true)
          return failure(:stale) if review.courses.empty? || wizard.review_token != review.token
          return failure(:invalid) if review.errors.any?

          save_courses(review)
          wizard.updated_count = review.courses.size
        end
        { success: true }
      rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved
        failure(:save_failed, course: @saving_course.name_and_code)
      rescue ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout
        failure(:stale)
      end

    private

      attr_reader :wizard, :step

      def save_courses(review)
        return save(review.forms.first) if review.selection.only_this_course?

        # Each bulk target has a fee change and gets its own changed_at on
        # save. Stamp their shared provider once, after all saves succeed.
        TouchSuppression.suppress { review.forms.each { |form| save(form) } }
        wizard.course.provider.update_changed_at
      end

      def save(form)
        @saving_course = form.course
        raise ActiveRecord::RecordInvalid, form.course unless form.save!
      end

      def failure(reason, **options)
        step.errors.add(:base, I18n.t("publish.fees.#{reason}", **options))
        { success: false, errors: step.errors }
      end
    end
  end
end
