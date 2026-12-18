# frozen_string_literal: true

module Publish
  module Courses
    module Fields
      class FeeUpdatesController < BaseController
        include Publish::FeeUpdate

        before_action :require_scope, except: :destroy

        def show
          prepare_page
        end

        def update
          @wizard.review_token = params[:review_token]
          unless @wizard.save_current_step
            prepare_page
            return render :show, status: :unprocessable_content
          end
          return redirect_to @wizard.next_step_path unless @wizard.final_step?

          complete_update
        end

        def destroy
          @wizard.clear_state
          redirect_after_edit
        end

      private

        def prepare_page
          @review = @wizard.review if @wizard.final_step?
          @courses = @review.courses.map(&:decorate) if @review
          @heading = t(@review ? "publish.fees.review" : "publish.fees.heading")
        end

        def complete_update
          @wizard.finish_journey
          if @wizard.step(:courses).only_this_course?
            course_updated_message t("publish.courses.fields.fees_and_financial_support.edit.heading")
          else
            flash[:success] = t("publish.fees.updated", count: @wizard.updated_count)
          end
          redirect_after_edit
        end

        def require_scope
          return if @wizard.valid_path_to_current_step?

          redirect_to @wizard.previous_step_path
        end
      end
    end
  end
end
