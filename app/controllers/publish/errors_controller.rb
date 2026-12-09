# frozen_string_literal: true

module Publish
  class ErrorsController < ApplicationController
    include Unauthenticated
    include ErrorPage

    skip_before_action :load_user_session, :clear_previous_cycle_year_in_session
  end
end
