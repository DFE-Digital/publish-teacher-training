# frozen_string_literal: true

require "rails_helper"

RSpec.describe OmniAuth::Strategies::GovukOneLoginGuarded do
  let(:app) { ->(_env) { [200, {}, %w[ok]] } }
  let(:options) do
    {
      name: :"one-login",
      client_id: "client-id",
      idp_base_url: "https://oidc.example.com",
      redirect_uri: "https://find.example.com/auth/one-login/callback",
      private_key: nil,
    }
  end
  let(:strategy) { described_class.new(app, options) }

  describe "#callback_phase" do
    before { allow(strategy).to receive(:session).and_return(session) }

    context "when the session has no oidc data" do
      let(:session) { {} }

      it "fails with session_expired without calling the gem's callback" do
        expect(OmniAuth::GovukOneLogin::Callback).not_to receive(:new)
        expect(strategy).to receive(:fail!).with(:session_expired)

        strategy.callback_phase
      end
    end

    context "when the session has an empty oidc hash" do
      let(:session) { { oidc: {} } }

      it "fails with session_expired" do
        expect(strategy).to receive(:fail!).with(:session_expired)

        strategy.callback_phase
      end
    end

    context "when the session has oidc data" do
      let(:session) { { oidc: { state_digest: "digest", nonce_digest: "nonce" } } }

      it "delegates to the gem's callback and returns its result" do
        allow_any_instance_of(OmniAuth::Strategies::GovukOneLogin) # rubocop:disable RSpec/AnyInstance
          .to receive(:callback_phase).and_return(:parent_result)
        expect(strategy).not_to receive(:fail!)

        expect(strategy.callback_phase).to eq(:parent_result)
      end
    end
  end
end
