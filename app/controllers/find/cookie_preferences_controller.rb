# frozen_string_literal: true

module Find
  class CookiePreferencesController < ApplicationController
    def show
      @cookie_preferences_form = CookiePreferencesForm.new(cookies)
    end

    def update
      return respond_to_choice if params[:hide]

      @cookie_preferences_form = CookiePreferencesForm.new(cookies, analytics_consent: analytics_consent_param)

      if @cookie_preferences_form.save
        respond_to_choice(flash: { analytics_consent: @cookie_preferences_form.analytics_consent })
      else
        respond_to do |format|
          format.html { render :show, status: :unprocessable_content }
          format.json { head :unprocessable_content }
        end
      end
    end

  private

    def respond_to_choice(**redirect_options)
      respond_to do |format|
        format.html { redirect_back(fallback_location: find_root_path, **redirect_options) }
        format.json { head :no_content }
      end
    end

    def analytics_consent_param
      params.expect(find_cookie_preferences_form: [:analytics_consent])[:analytics_consent]
    end
  end
end
