# frozen_string_literal: true

require "rails_helper"

describe "DELETE /candidate/account with One Login enabled", service: :find do
  before do
    FeatureFlag.activate(:candidate_accounts)
    CandidateAuthHelper.mock_auth

    post "/auth/find-developer"
    follow_redirect!
    follow_redirect!

    allow(Settings.one_login).to receive(:enabled).and_return(true)
  end

  it "ends the One Login session with the deleted candidate's id token" do
    delete "/candidate/account"

    location = URI(response.location)
    expect("#{location.scheme}://#{location.host}#{location.path}").to eq(Settings.one_login.logout_url)
    expect(Rack::Utils.parse_query(location.query)).to include(
      "id_token_hint" => "id_token",
      "post_logout_redirect_uri" => Settings.one_login.post_logout_url,
    )
  end

  it "sends no confirmation when a concurrent request already deleted the candidate" do
    allow(Candidates::DeleteService).to receive(:call).and_return(false)

    expect { delete "/candidate/account" }.not_to have_enqueued_mail(CandidateMailer, :account_deleted)
  end
end
