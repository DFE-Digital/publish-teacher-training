# frozen_string_literal: true

require "rails_helper"

RSpec.describe PublishReminderRecipientsQuery do
  subject(:query) { described_class.new(recruitment_cycle:) }

  let(:provider_a) { create(:provider) }
  let(:provider_b) { create(:provider) }
  let(:recruitment_cycle) { provider_a.recruitment_cycle }

  context "with a user of two providers" do
    let!(:user) { create(:user, providers: [provider_a, provider_b]) }

    it "includes the user once when both providers have a draft course" do
      create(:course, :draft_enrichment, provider: provider_a)
      create(:course, :draft_enrichment, provider: provider_b)

      expect(query.call).to contain_exactly(user)
    end

    it "includes the user when one provider has a rolled over course" do
      create(:course, :rolled_over_enrichment, provider: provider_a)
      create(:course, :published, provider: provider_b)

      expect(query.call).to contain_exactly(user)
    end

    it "excludes the user when neither provider has a draft or rolled over course" do
      create(:course, :published, provider: provider_a)
      create(:course, :withdrawn, provider: provider_b)

      expect(query.call).to be_empty
    end
  end

  it "includes only users of a provider with a draft or rolled over course" do
    user_a = create(:user, providers: [provider_a])
    create(:user, providers: [provider_b])
    create(:course, :draft_enrichment, provider: provider_a)
    create(:course, :published, provider: provider_b)

    expect(query.call).to contain_exactly(user_a)
  end

  it "includes a provider with a draft course alongside published ones" do
    user = create(:user, providers: [provider_a])
    create(:course, :published, provider: provider_a)
    create(:course, :draft_enrichment, provider: provider_a)

    expect(query.call).to contain_exactly(user)
  end

  it "excludes a provider with no courses, such as one that only ratifies" do
    create(:user, providers: [provider_a])

    expect(query.call).to be_empty
  end

  it "excludes a provider whose only draft course is discarded" do
    create(:user, providers: [provider_a])
    create(:course, :draft_enrichment, provider: provider_a).discard

    expect(query.call).to be_empty
  end

  it "excludes a provider whose only draft follows a published version" do
    create(:user, providers: [provider_a])
    create(:course, provider: provider_a, enrichments: [build(:course_enrichment, :subsequent_draft)])

    expect(query.call).to be_empty
  end

  it "excludes a user who is not a recipient for the cycle" do
    create(:user, :inactive, providers: [provider_a])
    create(:course, :draft_enrichment, provider: provider_a)

    expect(query.call).to be_empty
  end
end
