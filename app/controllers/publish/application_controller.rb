# frozen_string_literal: true

module Publish
  class ApplicationController < ::ApplicationController
    include Authentication
    include SuccessMessage
    include ConfirmLiveChanges

    before_action :check_interrupt_redirects
    before_action :clear_previous_cycle_year_in_session, unless: -> { RecruitmentCycle.upcoming_cycles_open_to_publish? }

    # Protect every action of a provider
    before_action :authorize_provider

    after_action :verify_authorized

    # DFE Analytics namespace
    def current_namespace
      "publish"
    end

  private

    def provider
      @provider ||= recruitment_cycle.providers.find_by!(provider_code: provider_code_param)
    end

    def recruitment_cycle
      @recruitment_cycle ||= Current.recruitment_cycle = RecruitmentCycle.find_by!(year: cycle_year)
    end

    def cycle_year
      @cycle_year ||= params[:recruitment_cycle_year] || params[:year] || Find::CycleTimetable.current_year
    end

    def show_errors_on_publish?
      params[:display_errors].present?
    end

    def check_interrupt_redirects
      return if current_user.nil? || current_user.accepted_terms?

      session[:redirect_back_to] = request.fullpath if request.get? || request.head?
      redirect_to publish_accept_terms_path
    end

    def clear_previous_cycle_year_in_session
      return if session[:cycle_year].to_i == Find::CycleTimetable.current_year

      session[:cycle_year] = nil
    end

    def authorize_provider
      authorize provider, :show? if provider_code_param.present?
    end

    def provider_code_param
      params[:provider_code] || params[:code]
    end
  end
end
