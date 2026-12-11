# frozen_string_literal: true

require "rails_helper"

module Publish
  describe UserAuthenticator do
    subject(:authenticator) { described_class.new(oauth:) }

    let(:issuer) { Authentications::DfESignInOmniAuth.new.issuer }
    let(:uid) { SecureRandom.uuid }
    let(:email) { "user@example.com" }

    let(:oauth) do
      OmniAuth::AuthHash.new(
        "provider" => "dfe",
        "uid" => uid,
        "info" => {
          "email" => email,
          "first_name" => "Jane",
          "last_name" => "Smith",
        },
      )
    end

    context "when the payload has no subject" do
      let(:uid) { "" }

      it "returns nil without linking" do
        create(:user, :without_dfe_signin, email:)

        expect { expect(authenticator.call).to be_nil }.not_to change(::Authentication, :count)
      end
    end

    context "when subject lookup is off" do
      before { allow(Rails.logger).to receive(:warn) }

      it "signs in the user with that email and links the subject" do
        user = create(:user, :without_dfe_signin, email:)

        expect(authenticator.call).to eq(user)
        expect(user.authentications.dfe_signin.pluck(:issuer, :subject_key)).to eq([[issuer, uid]])
      end

      it "signs in the user with that email when a different subject is linked, logging that it would refuse" do
        user = create(:user, email:)
        linked_subject = user.authentications.dfe_signin.sole.subject_key

        expect(authenticator.call).to eq(user)
        expect(user.authentications.dfe_signin.pluck(:subject_key)).to eq([linked_subject])
        expect(Rails.logger).to have_received(:warn).with("[UserAuthenticator] shadow: would refuse sign-in for user #{user.id}: a different subject is linked for this issuer")
      end

      it "signs in the user with that email without linking a subject held by another user, logging the switch" do
        holder = create(:user, email: "holder@example.com")
        holder.authentications.dfe_signin.sole.update!(subject_key: uid)
        user = create(:user, :without_dfe_signin, email:)

        expect(authenticator.call).to eq(user)
        expect(user.authentications).to be_empty
        expect(Rails.logger).to have_received(:warn).with("[UserAuthenticator] shadow: would sign in user #{holder.id} by subject instead of user #{user.id} by email")
      end

      it "signs in nobody when no user has that email, logging who the subject would sign in" do
        holder = create(:user, email: "holder@example.com")
        holder.authentications.dfe_signin.sole.update!(subject_key: uid)

        expect(authenticator.call).to be_nil
        expect(Rails.logger).to have_received(:warn).with("[UserAuthenticator] shadow: would sign in user #{holder.id} by subject; no user has this email")
      end
    end

    context "when subject lookup is on" do
      before { FeatureFlag.activate(:dfe_sign_in_subject_lookup) }

      context "when the subject is linked to a user" do
        let!(:user) { create(:user, email: "linked@example.com") }

        before { user.authentications.dfe_signin.sole.update!(subject_key: uid) }

        it "returns that user even when the payload email belongs to someone else" do
          create(:user, email:)

          expect(authenticator.call).to eq(user)
          expect(user.reload.email).to eq("linked@example.com")
        end
      end

      context "when the user with that email has no link for this issuer" do
        let!(:user) { create(:user, :without_dfe_signin, email:) }

        it "links the subject to the user and returns it" do
          expect(authenticator.call).to eq(user)
          expect(user.authentications.dfe_signin.pluck(:issuer, :subject_key)).to eq([[issuer, uid]])
        end

        it "links alongside a link from a previous issuer" do
          create(:authentication, :dfe_signin, authenticable: user, issuer: "https://old-oidc.example.com:443", subject_key: "old-subject")

          expect(authenticator.call).to eq(user)
          expect(user.authentications.dfe_signin.pluck(:issuer, :subject_key)).to contain_exactly(
            ["https://old-oidc.example.com:443", "old-subject"],
            [issuer, uid],
          )
        end

        it "updates the login date and names, keeping names the payload leaves blank" do
          oauth.info.last_name = ""

          freeze_time do
            authenticator.call

            expect(user.reload).to have_attributes(
              last_login_date_utc: Time.zone.now,
              first_name: "Jane",
              last_name: user.last_name,
            )
          end
        end
      end

      context "when only a candidate holds the subject" do
        it "returns nil" do
          create(:authentication, :dfe_signin, issuer:, subject_key: uid)

          expect(authenticator.call).to be_nil
        end
      end

      context "when no user has that email" do
        it "returns nil" do
          expect(authenticator.call).to be_nil
        end
      end
    end
  end
end
