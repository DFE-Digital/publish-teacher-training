# frozen_string_literal: true

require "rails_helper"

describe "Publish sign-in from a second DfE Sign-in subject with the same email", service: :publish do
  include DfESignInUserHelper

  let!(:user) { create(:user, providers: [create(:provider)]) }

  before do
    host! URI(Settings.base_url).host
    FeatureFlag.activate(:dfe_sign_in_subject_lookup)
  end

  it "refuses the sign-in and leaves the account linked to the first subject" do
    allow(Rails.logger).to receive(:warn)

    expect {
      get "/auth/dfe/callback", headers: { "omniauth.auth" => user_exists_in_dfe_sign_in(user:, subject_key: "second-subject") }
    }.to not_change(Session, :count).and not_change(Authentication, :count)

    expect(response).to redirect_to(user_not_found_path)
    expect(Rails.logger).to have_received(:warn).with("[UserAuthenticator] refused sign-in for user #{user.id}: email matches but a different subject is linked for this issuer")
  end
end
