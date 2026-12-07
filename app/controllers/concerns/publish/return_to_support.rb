# frozen_string_literal: true

module Publish
  # Lets Support send an admin into a Publish flow and bring them back afterwards.
  #
  # Controllers including this concern must also include a path module (or define):
  # - support_completion_path(state)
  # - publish_completion_path
  #
  # State for the Support return trip lives under params[:support_return]
  # so it cannot collide with Publish's own query params (e.g. page).
  # Only flat values pass through; nested hashes and arrays are dropped.
  #
  # Optional params[:back_to] is an internal path for Cancel/Back only. After a
  # successful action, use completion_path (not back_to) so destroy never returns to
  # a deleted record's show page. back_to is not forwarded onto the action URL.
  module ReturnToSupport
    extend ActiveSupport::Concern

    included do
      helper_method :returning_to_support?,
                    :support_return_params,
                    :completion_path,
                    :back_path
    end

  private

    def returning_to_support?
      params[:return_to] == "support" && current_user&.admin?
    end

    def support_return_state
      raw = params[:support_return]
      return {} unless raw.is_a?(ActionController::Parameters)

      raw.to_unsafe_h.each_with_object({}) { |(key, value), result|
        next unless flat_support_return_value?(value)

        result[key.to_sym] = value
      }.compact_blank
    end

    def flat_support_return_value?(value)
      !value.is_a?(Hash) && !value.is_a?(Array)
    end

    def support_return_params
      return {} unless returning_to_support?

      state = support_return_state
      { return_to: "support" }.tap do |result|
        result[:support_return] = state if state.present?
      end
    end

    def completion_path
      returning_to_support? ? support_completion_path(support_return_state) : publish_completion_path
    end

    def back_path
      (returning_to_support? && url_from(params[:back_to])) || completion_path
    end
  end
end
