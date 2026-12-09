# frozen_string_literal: true

module Find
  class ErrorsController < ApplicationController
    include ErrorPage

    skip_before_action :load_session, :redirect_to_cycle_has_ended_if_find_is_down, :redirect_to_maintenance_page_if_flag_is_active
    helper_method :load_clarity?, :show_cookie_banner?

  private

    def authenticated?
      false
    end

    def load_clarity?
      false
    end

    def show_cookie_banner?
      false
    end
  end
end
