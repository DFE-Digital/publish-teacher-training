# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261209131000_stamp_user_authentications_with_issuer")

describe StampUserAuthenticationsWithIssuer do
  let(:issuer) { Authentications::DfESignInOmniAuth.new.issuer }

  def unstamped_link(user, subject_key: SecureRandom.uuid)
    user.authentications.sole.tap { it.update!(issuer: nil, subject_key:) }
  end

  it "stamps user links with the issuer, drops subjects shared between users and duplicates of a stamped link, and leaves candidates alone" do
    allow(Rails.env).to receive(:production?).and_return(true)
    linked = unstamped_link(create(:user))
    shared = create_list(:user, 2).map { unstamped_link(it, subject_key: "shared-subject") }
    relinked_during_deploy = create(:user)
    duplicate = Authentication.new(authenticable: relinked_during_deploy, provider: :dfe_signin, issuer: nil, subject_key: relinked_during_deploy.authentications.sole.subject_key).tap { it.save!(validate: false) }
    candidate = create(:authentication, :dfe_signin, subject_key: "shared-subject")

    described_class.new.up

    expect(Authentication.where(id: [linked, *shared, duplicate, relinked_during_deploy.authentications.first, candidate]).pluck(:id, :issuer)).to contain_exactly(
      [linked.id, issuer],
      [relinked_during_deploy.authentications.where.not(id: duplicate).sole.id, issuer],
      [candidate.id, nil],
    )
  end

  it "leaves links untouched outside production, where they hold production subjects from the restored dump" do
    linked = unstamped_link(create(:user))
    shared = create_list(:user, 2).map { unstamped_link(it, subject_key: "shared-subject") }

    expect { described_class.new.up }.not_to(change { Authentication.where(id: [linked, *shared]).pluck(:id, :issuer) })
  end
end
