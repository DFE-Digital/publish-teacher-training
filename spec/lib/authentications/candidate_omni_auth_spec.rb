require "rails_helper"

module Authentications
  RSpec.describe CandidateOmniAuth do
    subject { described_class.new }

    describe ".sign_in_path" do
      context "when Setting.one_login.enabled is false" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(false)
        end

        it "signs candidates in with the developer strategy" do
          expect(described_class.sign_in_path).to eq("/auth/find-developer")
        end
      end

      context "when Setting.one_login.enabled is true" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(true)
        end

        it "signs candidates in with One Login" do
          expect(described_class.sign_in_path).to eq("/auth/one-login")
        end
      end

      context "when Setting.one_login.enabled is false and env is production" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(false)
          allow(Rails.env).to receive(:production?).and_return(true)
        end

        it "signs candidates in with One Login, as the developer strategy is never registered in production" do
          expect(described_class.sign_in_path).to eq("/auth/one-login")
        end
      end
    end

    describe "#provider" do
      context "when Setting.one_login.enabled is false" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(false)
        end

        it "sets provider to :find_developer" do
          expect(subject.provider).to eq(:find_developer)
        end
      end

      context "when Setting.one_login.enabled is true" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(true)
        end

        it "sets provider to :govuk_one_login" do
          expect(subject.provider).to eq(:govuk_one_login_guarded)
        end
      end
    end

    describe "#options" do
      context "when one_login" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(true)
        end

        it "sets provider to :govuk_one_login" do
          expected = {
            name: :"one-login",
            client_id: Settings.one_login.identifier,
            idp_base_url: Settings.one_login.idp_base_url,
            scope: "openid email",
            redirect_uri: "http://find.localhost/auth/one-login/callback",
            private_key: nil,
          }
          expect(subject.options).to eq(expected)
        end
      end

      context "when find_developer" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(false)
        end

        it "sets provider to :govuk_one_login" do
          expected = {
            name: "find-developer",
            fields: %i[uid email],
            uid_field: :uid,
            path_prefix: "/auth",
            callback_path: "/auth/find-developer/callback",
          }

          expect(subject.options).to eq(expected)
        end
      end
    end

    describe "#config" do
      context "when Setting.one_login.enabled is false and env is production" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(false)
          allow(Rails.env).to receive(:production?).and_return(true)
        end

        it "does not yield" do
          expect { |b| subject.config(&b) }.not_to yield_control
        end
      end

      context "when Setting.one_login.enabled is false and env is not production" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(false)
          allow(Rails.env).to receive(:production?).and_return(false)
        end

        it "does yield" do
          expect { |b| subject.config(&b) }.to yield_control
        end
      end

      context "when Setting.one_login.enabled is true" do
        before do
          allow(Settings.one_login).to receive(:enabled).and_return(true)
        end

        it "sets provider to :govuk_one_login" do
          expect(subject.provider).to eq(:govuk_one_login_guarded)
        end
      end
    end
  end
end
