# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Testing Errors render", service: :find, type: :request do
  describe "not_acceptable - GET /results.*" do
    before do
      create(:course, :secondary)
    end

    it "returns html response when json format is not found" do
      get "/results.json"

      expect(response).to have_http_status(:not_acceptable)
      expect(response.body).to include("The format requested is not available")
    end
  end

  describe "not_found - GET /courses/not/found" do
    it "returns html response when json format is not found" do
      get "/course/not/found"

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body.text.squish).to include("Page not found If you typed a web address, check it is correct. If you pasted the web address, check you copied the entire address.")
    end
  end

  describe "analytics on error pages" do
    it "loads no Clarity" do
      allow(Rails.env).to receive(:production?).and_return(true)

      with_production_error_pages { get "/no-such-page" }

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body.css("script[src*='clarity']")).to be_empty
    end

    it "shows no cookie banner" do
      FeatureFlag.activate(:find_analytics_consent)

      with_production_error_pages { get "/no-such-page" }

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body.css(".govuk-cookie-banner")).to be_empty
    end
  end

  describe "not_found - GET /course/:provider_code/:missing_course_code" do
    it "logs the rescued exception with its first backtrace line" do
      provider = create(:provider)
      allow(Rails.logger).to receive(:info).and_call_original

      get "/course/#{provider.provider_code}/NOPE"

      expect(response).to have_http_status(:not_found)
      expect(Rails.logger).to have_received(:info).with(
        message: "rescue_from handled ActiveRecord::RecordNotFound",
        payload: {
          exception: "ActiveRecord::RecordNotFound",
          exception_message: a_string_starting_with("Couldn't find Course"),
          backtrace: a_string_matching(/\S/),
        },
      )
    end

    it "reports a logging failure and still renders not found" do
      provider = create(:provider)
      allow(Rails.logger).to receive(:info).and_raise(IOError)
      allow(Rails.error).to receive(:report)

      get "/course/#{provider.provider_code}/NOPE"

      expect(response).to have_http_status(:not_found)
      expect(Rails.error).to have_received(:report).with(an_instance_of(IOError), handled: true)
    end
  end

  describe "internal_server_error" do
    it "returns html response when json format is not found" do
      allow(Sentry).to receive(:capture_exception)
      allow(Rails.env).to receive(:test?).and_return(false) # allow error to render template
      allow(RecruitmentCycle).to receive(:current).and_raise(StandardError)

      get "/course/not/found"

      expect(Sentry).to have_received(:capture_exception).with(StandardError)
      expect(response).to have_http_status(:internal_server_error)
      expect(response.parsed_body.text.squish).to include("Sorry, there’s a problem with the service Try again later.")
    end

    it "renders the Find error page when the database is unreachable" do
      enable_features(:send_request_data_to_bigquery)
      allow(DfE::Analytics::SendEvents).to receive(:do).and_raise(ActiveRecord::ConnectionNotEstablished)
      allow(Sentry).to receive(:capture_exception)

      with_database_unreachable { get "/" }

      expect(response).to have_http_status(:internal_server_error)
      expect(response.media_type).to eq("text/html")
      expect(response.parsed_body.text.squish).to include("Find teacher training courses", "Sorry, there’s a problem with the service Try again later.")
    end

    it "renders the error page when an after action fails after rendering" do
      enable_features(:send_request_data_to_bigquery)
      allow(DfE::Analytics::SendEvents).to receive(:do).and_raise(ActiveRecord::ConnectionNotEstablished)
      allow(Sentry).to receive(:capture_exception)

      with_production_error_pages { get "/accessibility" }

      expect(response).to have_http_status(:internal_server_error)
      expect(response.media_type).to eq("text/html")
      expect(response.parsed_body.text.squish).to include("Find teacher training courses", "Sorry, there’s a problem with the service Try again later.")
      expect(Sentry).to have_received(:capture_exception).with(ActiveRecord::ConnectionNotEstablished).at_least(:once)
    end
  end
end
