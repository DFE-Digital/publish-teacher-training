# frozen_string_literal: true

require "rails_helper"

RSpec.describe Publish::Fields::FeesAndFinancialSupportForm, type: :model do
  subject(:form) { described_class.new(course, params:) }

  let(:params) { {} }

  describe "#changed_fields" do
    let(:course) do
      build(:course, fee_uk_eu: 9250, fee_international: 14_000, fee_schedule: "One\nTwo", additional_fees: nil)
    end

    it "distinguishes clearing a field from submitting the same values in browser format" do
      params.merge!(fee_uk_eu: "9250", fee_international: "", fee_schedule: "One\r\nTwo", additional_fees: "")

      expect(form.changed_fields).to eq(fee_international: "")
    end

    it "ignores blank and trailing whitespace without flattening lines or losing fee changes" do
      course.financial_support = "Bursary"
      params.merge!(fee_uk_eu: "9500", fee_schedule: "One\r\n\r\nTwo", additional_fees: " ", financial_support: "Bursary \r\n")

      expect(form.changed_fields).to eq(fee_uk_eu: "9500", fee_schedule: "One\r\n\r\nTwo")
    end

    it "treats replacing real content with whitespace as a clear" do
      params[:fee_schedule] = " \r\n"

      expect(form.changed_fields).to eq(fee_schedule: "")
    end
  end

  describe "#save!" do
    let(:course) { create(:course, fee_uk_eu: 9250) }

    it "upgrades a rolled-over enrichment even when the fees are unchanged" do
      enrichment = course.enrichments.create!(version: 1, status: :rolled_over)
      params[:fee_uk_eu] = "9250"

      expect(form.save!).to be(true)

      course.valid?(:publish)
      expect(course.errors[:placement_selection_criteria]).to be_present
      expect(enrichment.reload).to have_attributes(version: 2, status: "rolled_over")
    end

    it "leaves a draft alone when the fees are invalid" do
      draft = course.enrichments.create!(version: 1, status: :draft)
      params[:fee_uk_eu] = -1

      expect(form.save!).to be(false)
      expect(draft.reload.version).to eq(1)
      expect(course.reload.fee_uk_eu).to eq(9250)
    end

    it "rolls back the fee change if the draft cannot be upgraded" do
      draft = course.enrichments.create!(version: 1, status: :draft)
      params[:fee_uk_eu] = 9251
      allow(draft).to receive(:update!).and_raise(ActiveRecord::RecordInvalid.new(draft))

      expect { form.save! }.to raise_error(ActiveRecord::RecordInvalid)
      expect(course.reload.fee_uk_eu).to eq(9250)
      expect(draft.reload.version).to eq(1)
    end

    it "keeps published content on its original version when fees go live" do
      published = course.enrichments.create!(version: 1, status: :published)
      params[:fee_uk_eu] = 9251

      form.save!

      expect(course.reload.fee_uk_eu).to eq(9251)
      expect(course.enrichments).to contain_exactly(published)
      expect(published.reload).to have_attributes(version: 1, status: "published")
    end
  end

  context "when course is fee based and can sponsor student visas" do
    let(:course) { create(:course, :fee_type_based, funding: "fee", can_sponsor_student_visa: true, fee_uk_eu: nil, fee_international: nil) }

    it "requires fee_uk_eu to be present" do
      form.validate
      expect(form.errors[:fee_uk_eu]).to include("Enter fee for UK citizens")
    end

    it "requires fee_international to be present when course can sponsor student visas" do
      form.validate
      expect(form.errors[:fee_international]).to include("Enter fee for non-UK citizens")
    end

    it "validates integer values for fees and upper bound" do
      params.merge!(fee_uk_eu: "100.50", fee_international: 100_001)
      form.validate

      expect(form.errors[:fee_uk_eu]).to include("Course fee for UK citizens must not include pence, like 1000 or 1500")
      expect(form.errors[:fee_international]).to include("Course fee for non-UK citizens must be less than or equal to £100,000")
    end

    it "validates not a number for international fee" do
      params.merge!(fee_uk_eu: 1000, fee_international: "abc")
      form.validate
      expect(form.errors[:fee_international]).to include("Course fee for non-UK citizens must be a valid number")
    end
  end

  context "when course is salary based" do
    let(:course) { create(:course, :with_salary, funding: "salary") }

    it "does not require fee fields" do
      form.validate
      expect(form.errors[:fee_uk_eu]).to be_empty
      expect(form.errors[:fee_international]).to be_empty
    end

    it "validates word counts for schedule, additional fees and financial support" do
      params.merge!(
        fee_schedule: Faker::Lorem.words(number: 51).join(" "),
        additional_fees: Faker::Lorem.words(number: 51).join(" "),
        financial_support: Faker::Lorem.words(number: 51).join(" "),
      )
      form.validate

      expect(form.errors[:fee_schedule]).to include("Fee schedule must be 50 words or less")
      expect(form.errors[:additional_fees]).to include("Additional fees must be 50 words or less")
      expect(form.errors[:financial_support]).to include("Financial support must be 50 words or less")
    end
  end
end
