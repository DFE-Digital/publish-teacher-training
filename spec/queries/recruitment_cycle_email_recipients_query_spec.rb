# frozen_string_literal: true

require "rails_helper"

RSpec.describe RecruitmentCycleEmailRecipientsQuery do
  subject(:recipients) { described_class.new(recruitment_cycle:).call }

  let(:provider) { create(:provider) }
  let(:recruitment_cycle) { provider.recruitment_cycle }

  it "includes an active user with permission on a provider in the cycle" do
    user = create(:user, providers: [provider])

    expect(recipients).to contain_exactly(user)
  end

  it "includes a user only once when they have several providers" do
    user = create(:user, providers: [provider, create(:provider)])

    expect(recipients).to contain_exactly(user)
  end

  it "excludes inactive users" do
    create(:user, :inactive, providers: [provider])

    expect(recipients).to be_empty
  end

  it "excludes admins" do
    create(:user, :admin, providers: [provider])

    expect(recipients).to be_empty
  end

  it "excludes users whose only provider is discarded" do
    create(:user, providers: [create(:provider, :discarded)])

    expect(recipients).to be_empty
  end

  it "excludes users whose providers are in another cycle" do
    create(:user, providers: [create(:provider, :next_recruitment_cycle)])

    expect(recipients).to be_empty
  end
end
