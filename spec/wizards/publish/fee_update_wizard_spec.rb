# frozen_string_literal: true

require "rails_helper"

RSpec.describe Publish::FeeUpdateWizard, travel: mid_cycle(2027) do
  let(:provider) { create(:provider) }
  let(:user) { create(:user, :with_provider, provider:) }
  let(:course) { create(:course, provider:, fee_uk_eu: 9000, qualification: :pgce_with_qts, study_mode: :full_time) }

  def wizard_for(scope, source: course)
    wizard = described_class.for(course: source, user:, current_step: :check_answers)
    wizard.state_store.write(scope:, changes: { fee_uk_eu: "9500" })
    wizard
  end

  describe "course options" do
    {
      qts: "All QTS fee-paying courses",
      pgce_with_qts: "All QTS with PGCE fee-paying courses",
      pgde_with_qts: "All QTS with PGDE fee-paying courses",
      undergraduate_degree_with_qts: "All Teacher degree apprenticeship (TDA) with QTS fee-paying courses",
      pgce: "PGCE only (without QTS) fee-paying courses",
      pgde: "PGDE only (without QTS) fee-paying courses",
    }.each do |qualification, label|
      it "names the #{qualification} qualification" do
        course.qualification = qualification
        expect(wizard_for("qualification").step(:courses).label).to eq(label)
      end
    end

    it "keeps the three study modes separate, including courses offering both" do
      part_time = create(:course, provider:, study_mode: :part_time, fee_uk_eu: 9000)
      combined = create(:course, provider:, study_mode: :full_time_or_part_time, fee_uk_eu: 9000)

      [course, part_time, combined].each do |source|
        wizard = wizard_for("study_mode", source:)
        expect(wizard.review.courses).to contain_exactly(source)
        expect(wizard.review.selection.label).to eq("All #{source.study_mode_description} fee-paying courses")
      end
    end

    it "distinguishes PGCE with QTS from PGDE with QTS" do
      matching = create(:course, provider:, qualification: :pgce_with_qts, study_mode: :part_time, fee_uk_eu: 8000)
      create(:course, provider:, qualification: :pgde_with_qts, fee_uk_eu: 8000)

      expect(wizard_for("qualification").review.courses).to contain_exactly(course, matching)
    end
  end

  describe "review and save" do
    it "only changes eligible courses of this provider in the same cycle" do
      other_cycle = create(:provider, :next_recruitment_cycle, provider_code: provider.provider_code)
      create(:course, provider: other_cycle, fee_uk_eu: 8000)
      create(:course, fee_uk_eu: 8000)
      create(:course, provider:, funding: :salary)
      create(:course, provider:, funding: :apprenticeship, qualification: :undergraduate_degree_with_qts)
      create(:course, provider:, fee_uk_eu: 8000).discard!
      create(:course, provider:, fee_uk_eu: 8000, enrichments: [build(:course_enrichment, :withdrawn)])
      unchanged = create(:course, provider:, fee_uk_eu: 9500, enrichments: [build(:course_enrichment, :v1)])
      rolled = create(:course, provider:, fee_uk_eu: 8000, enrichments: [build(:course_enrichment, :v1, :rolled_over)])
      live = create(:course, provider:, fee_uk_eu: 8000, enrichments: [build(:course_enrichment, :v1, :published)])

      wizard = wizard_for("all")
      expect(wizard.review.courses).to contain_exactly(course, rolled, live)
      expect(wizard.review).to be_live
      expect(rolled.enrichments.first.version).to eq(1)
      wizard.review_token = wizard.review.token
      expect { wizard.save_current_step }.to(change { live.reload.last_published_at })
      expect(live.fee_uk_eu).to eq(9500)
      expect(live.enrichments.first.version).to eq(1)
      expect(rolled.reload.enrichments.first).to have_attributes(version: 2, status: "rolled_over")
      expect(unchanged.reload.enrichments.first.version).to eq(1)
    end

    it "does not tell providers that scheduled courses will change on Find immediately" do
      scheduled = create(:course, :published, provider: create(:provider, :next_recruitment_cycle), fee_uk_eu: 9000)
      expect(wizard_for("only_this_course", source: scheduled).review).not_to be_live
    end
  end
end
