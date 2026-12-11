# frozen_string_literal: true

require "rails_helper"

RSpec.describe RecruitmentCycleEmail do
  describe "associations" do
    it { is_expected.to belong_to(:user) }
    it { is_expected.to belong_to(:recruitment_cycle) }
  end

  describe "validations" do
    it "rejects an unknown kind" do
      email = build(:recruitment_cycle_email, kind: "unknown")

      expect(email).not_to be_valid
      expect(email.errors[:kind]).to include("is not included in the list")
    end
  end

  describe "the unique index" do
    let(:user) { create(:user) }
    let(:recruitment_cycle) { find_or_create(:recruitment_cycle) }

    before { create(:recruitment_cycle_email, user:, recruitment_cycle:, kind: "rollover") }

    it "rejects a second email of the same kind for the same user and cycle" do
      expect { create(:recruitment_cycle_email, user:, recruitment_cycle:, kind: "rollover") }
        .to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "allows a different kind for the same user and cycle" do
      expect { create(:recruitment_cycle_email, user:, recruitment_cycle:, kind: "cycle_open") }
        .to change(described_class, :count).by(1)
    end

    it "allows the same kind for the same user in another cycle" do
      next_cycle = find_or_create(:recruitment_cycle, :next)

      expect { create(:recruitment_cycle_email, user:, recruitment_cycle: next_cycle, kind: "rollover") }
        .to change(described_class, :count).by(1)
    end
  end

  it "is deleted with its user" do
    email = create(:recruitment_cycle_email)

    email.user.delete

    expect(described_class.exists?(email.id)).to be(false)
  end
end
