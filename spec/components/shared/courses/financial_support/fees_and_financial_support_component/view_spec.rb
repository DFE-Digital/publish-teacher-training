# frozen_string_literal: true

require "rails_helper"

describe Shared::Courses::FinancialSupport::FeesAndFinancialSupportComponent::View, type: :component do
  context "Salaried courses" do
    it "renders salaried course section if the course has a salary" do
      enrichment = create(:course_enrichment)
      course = create(:course, funding: "salary", qualification: "pgce_with_qts", enrichments: [enrichment]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("How salaried courses work")
    end

    it "does not render salaried course section if the course does not have a salary" do
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", enrichments: [enrichment], subjects: [build(:secondary_subject, bursary_amount: "3000")]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).not_to include("How salaried courses work")
    end
  end

  context "Salaried course salary details" do
    it "renders the salary fee details for cycles after 2026" do
      recruitment_cycle = find_or_create(:recruitment_cycle, year: 2027)
      provider = create(:provider, recruitment_cycle:)
      enrichment = create(:course_enrichment, salary_fee_details: "Trainees may need to pay for a DBS check")
      course = create(:course, funding: "salary", qualification: "pgce_with_qts", provider:, enrichments: [enrichment]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("Trainees may need to pay for a DBS check")
    end

    it "renders the salary details for cycles up to 2026" do
      recruitment_cycle = find_or_create(:recruitment_cycle, year: 2026)
      provider = create(:provider, recruitment_cycle:)
      enrichment = create(:course_enrichment, salary_details: "We pay the unqualified teacher salary", salary_fee_details: nil)
      course = create(:course, funding: "salary", qualification: "pgce_with_qts", provider:, enrichments: [enrichment]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("We pay the unqualified teacher salary")
    end
  end

  context "Courses excluded from bursary" do
    it "renders the student loans section if the course is excluded from bursary" do
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", enrichments: [enrichment], name: "Drama", subjects: [build(:secondary_subject), build(:secondary_subject)]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("You may be eligible for student loans to cover the cost of your tuition fee or to help with living costs.")
    end
  end

  context "Courses with bursary" do
    it "renders the bursary section if the course has a bursary" do
      FeatureFlag.activate(:bursaries_and_scholarships_announced)
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", enrichments: [enrichment], name: "History", subjects: [build(:secondary_subject, bursary_amount: "2000"), build(:secondary_subject)]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("Bursaries")
      expect(result.text).to include("Bursaries of £2,000 are available to eligible trainees.")
    end
  end

  context "Courses with scholarship and bursary" do
    it "renders the scholarships and bursary section" do
      FeatureFlag.activate(:bursaries_and_scholarships_announced)
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", enrichments: [enrichment], name: "History", subjects: [build(:secondary_subject, :history, bursary_amount: "2000", scholarship: "1000"), build(:secondary_subject, :drama)]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("Bursaries and scholarships")
      expect(result.text).to include("Bursaries of £2,000 and scholarships of £1,000 are available to eligible trainees.")
    end
  end

  context "Courses with student loans" do
    it "renders the student loans section if the course is not salaried, does not have a bursary or scholarship and does not meet bursary exclusion criteria" do
      FeatureFlag.activate(:bursaries_and_scholarships_announced)
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", enrichments: [enrichment], name: "Drama", subjects: [create(:primary_subject), create(:secondary_subject)]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("You may be eligible for student loans to cover the cost of your tuition fee or to help with living costs.")
      expect(result.text).not_to include("Details of financial support for courses starting in the")
    end
  end

  context "Courses with a bursary when bursaries and scholarships are not announced" do
    it "renders the holding message in place of the bursary amount" do
      FeatureFlag.deactivate(:bursaries_and_scholarships_announced)
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", enrichments: [enrichment], name: "History", subjects: [build(:secondary_subject, bursary_amount: "2000"), build(:secondary_subject)]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("Bursaries")
      expect(result.text).to include("Details of financial support for courses starting in the")
    end
  end

  context "Courses in a later recruitment cycle when bursaries and scholarships are not announced" do
    it "names the course's own academic year rather than the current one" do
      FeatureFlag.deactivate(:bursaries_and_scholarships_announced)
      recruitment_cycle = create(:recruitment_cycle, :next)
      provider = create(:provider, recruitment_cycle:)
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", provider:, enrichments: [enrichment], name: "History", subjects: [build(:secondary_subject, bursary_amount: "2000")]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("courses starting in the #{recruitment_cycle.year} to #{recruitment_cycle.year.to_i + 1} academic year")
    end
  end

  context "Courses in a recruitment cycle that has already run" do
    it "does not hold back financial support that was announced a year ago" do
      FeatureFlag.deactivate(:bursaries_and_scholarships_announced)
      recruitment_cycle = create(:recruitment_cycle, :previous)
      provider = create(:provider, recruitment_cycle:)
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", provider:, enrichments: [enrichment], name: "History", subjects: [build(:secondary_subject, bursary_amount: "2000")]).decorate

      result = render_inline(described_class.new(course))

      expect(result.text).not_to include("will be released soon")
      expect(result.text).to include("You may be eligible for student loans")
    end
  end

  context "Fee paying courses" do
    it "renders the fees section" do
      enrichment = create(:course_enrichment)
      course = create(:course, :secondary, funding: "fee", fee_uk_eu: 5000, fee_details: "Some fee details", enrichments: [enrichment], name: "Music").decorate

      result = render_inline(described_class.new(course))

      expect(result.text).to include("Enter details about fees and financial support")
    end
  end

  context "Part-time course fees" do
    it "tells candidates the fee may change and links to the provider on part-time courses" do
      %w[part_time full_time_or_part_time].each do |study_mode|
        course = create(:course, funding: "fee", study_mode:, fee_uk_eu: 10_050, enrichments: [create(:course_enrichment)]).decorate

        result = render_inline(described_class.new(course))

        expect(result).to have_css("h3", text: "Total part time course fee")
        expect(result).to have_link(
          "Contact #{course.provider_name}",
          href: Rails.application.routes.url_helpers.provider_publish_provider_recruitment_cycle_course_path(course.provider_code, course.recruitment_cycle_year, course.course_code),
        )
      end
    end

    it "does not show on full time courses" do
      course = create(:course, funding: "fee", study_mode: "full_time", fee_uk_eu: 10_050, enrichments: [create(:course_enrichment)]).decorate

      result = render_inline(described_class.new(course))

      expect(result).to have_no_css("h3", text: "Total part time course fee")
    end
  end
end
