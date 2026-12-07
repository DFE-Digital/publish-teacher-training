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
  # support_return[back_to] is an internal path for Cancel/Back only. After a
  # successful action, use completion_path (not back_to) so destroy never returns to
  # a deleted record's show page. back_to is never passed to support_completion_path.
  module ReturnToSupport
    extend ActiveSupport::Concern

    REQUIRED_PATH_METHODS = %i[support_completion_path publish_completion_path].freeze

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
      if returning_to_support?
        call_return_path(:support_completion_path, support_return_state.except(:back_to))
      else
        call_return_path(:publish_completion_path)
      end
    end

    def back_path
      (returning_to_support? && url_from(support_return_state[:back_to])) || completion_path
    end

    def call_return_path(name, *args)
      unless respond_to?(name, true)
        raise NotImplementedError,
              "#{self.class.name} includes Publish::ReturnToSupport but does not define " \
              "#{name}. Include a Publish::ReturnPaths module."
      end

      send(name, *args)
    end
  end
end
