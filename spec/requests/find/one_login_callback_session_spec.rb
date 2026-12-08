# frozen_string_literal: true

require "rails_helper"

RSpec.describe "One Login callback without oidc session", service: :find, type: :request do
  around do |example|
    previous = OmniAuth.config.test_mode
    OmniAuth.config.test_mode = false
    example.run
  ensure
    OmniAuth.config.test_mode = previous
  end

  before do
    FeatureFlag.activate(:candidate_accounts)
    allow(Sentry).to receive(:capture_message)
    allow(ErrorReporting::RateLimiter).to receive(:report?).and_return(true)
  end

  # The callback fails in verify_state before the key is used to talk to One Login.
  let(:private_key) { OpenSSL::PKey::RSA.new(2048) }

  def call_one_login_callback(session:)
    options = {
      name: :"one-login",
      client_id: "client-id",
      idp_base_url: "https://oidc.example.com/",
      redirect_uri: "http://find.localhost/auth/one-login/callback",
      private_key: private_key,
    }

    inject_session = Class.new do
      def initialize(app, session)
        @app = app
        @session = session
      end

      def call(env)
        env.merge!(Rails.application.env_config)
        env["rack.session"] = @session
        @app.call(env)
      end
    end

    stack = Rack::Builder.new do
      use inject_session, session
      use OmniAuth::Builder do
        provider :govuk_one_login, options
      end
      run ->(_env) { [404, {}, %w[fallback]] }
    end

    Rack::MockRequest.new(stack).get(
      "http://find.localhost/auth/one-login/callback?code=abc&state=xyz",
    )
  end

  shared_examples "fails with callback_state_mismatch" do
    it "redirects to the failure endpoint and renders the error page" do
      omniauth_response = call_one_login_callback(session:)

      expect(omniauth_response.status).to eq(302)

      location = URI(omniauth_response.headers["Location"])
      expect(location.path).to eq("/auth/failure")
      expect(Rack::Utils.parse_query(location.query)).to include(
        "message" => "callback_state_mismatch",
        "strategy" => "one-login",
      )

      get "#{location.path}?#{location.query}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Authentication error")
    end
  end

  context "when the session has no oidc data" do
    let(:session) { {} }

    include_examples "fails with callback_state_mismatch"
  end

  context "when the session has an empty oidc hash" do
    let(:session) { { oidc: {} } }

    include_examples "fails with callback_state_mismatch"
  end
end
