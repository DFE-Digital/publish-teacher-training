require "rails_helper"

RSpec.describe Authentication, type: :model do
  let(:auth) { create(:authentication, :developer) }
  let(:candidate) { create(:candidate, :logged_in) }

  it "is associated with an authenticable" do
    expect(auth.authenticable).to be_a(Candidate)
  end

  it "authenticable is unique given provider" do
    authentication = candidate.authentications.last.dup
    expect(authentication).not_to be_valid
    expect(authentication.errors.full_messages).to include("Authenticable should be unique to the given provider")
  end

  it "is valid" do
    authentication = candidate.authentications.first
    expect(authentication).to be_valid
  end

  it "lets the database hold one user per issuer and subject, leaving candidates out" do
    link = create(:user).authentications.sole
    duplicate = described_class.new(authenticable: create(:user), provider: :dfe_signin, issuer: link.issuer, subject_key: link.subject_key)
    create(:authentication, :dfe_signin, issuer: link.issuer, subject_key: link.subject_key)

    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
