# frozen_string_literal: true

require "rails_helper"

RSpec.describe API::Public::V1::SerializableCourse do
  subject { JSON.parse(resource.as_jsonapi.to_json) }

  let(:enrichment) { build(:course_enrichment, :published, about_course: "About the course") }
  let(:course) { create(:course, :with_accrediting_provider, enrichments: [enrichment], funding: "apprenticeship") }
  let(:resource) { described_class.new(object: course) }

  it "sets type to courses" do
    expect(resource.jsonapi_type).to eq(:courses)
  end

  it { is_expected.to have_type("courses") }

  it { is_expected.to have_attribute(:about_course).with_value(nil) }
  it { is_expected.to have_attribute(:about_accredited_body).with_value(course.accrediting_provider.about_us) }
  it { is_expected.to have_attribute(:accredited_body_code).with_value(course.accredited_provider_code) }
  it { is_expected.to have_attribute(:age_minimum).with_value(3) }
  it { is_expected.to have_attribute(:age_maximum).with_value(7) }
  it { is_expected.to have_attribute(:applications_open_from).with_value(course.recruitment_cycle.application_start_date.iso8601) }
  it { expect(subject["attributes"]["applications_open_from"]).to match(/\d{4}-\d{2}-\d{2}/) }
  it { is_expected.to have_attribute(:bursary_amount).with_value(nil) }

  context "when financial_incentives are present" do
    before { FeatureFlag.activate(:bursaries_and_scholarships_announced) }

    let(:course) { create(:course, :with_accrediting_provider, enrichments: [enrichment], level: "secondary", subjects: [find_or_create(:secondary_subject, :physics)]) }

    it { is_expected.to have_attribute(:scholarship_amount).with_value("26000") }
    it { is_expected.to have_attribute(:bursary_amount).with_value("24000") }
  end

  context "when hidden future financial_incentives are present" do
    before do
      FeatureFlag.activate(:bursaries_and_scholarships_announced)
      create(:financial_incentive, :hidden, subject: physics, year: 2027, bursary_amount: "99999", scholarship: "88888")
    end

    let(:physics) { find_or_create(:secondary_subject, :physics) }
    let(:course) { create(:course, :with_accrediting_provider, enrichments: [enrichment], level: "secondary", subjects: [physics]) }

    it { is_expected.to have_attribute(:scholarship_amount).with_value("26000") }
    it { is_expected.to have_attribute(:bursary_amount).with_value("24000") }
  end

  context "when every financial incentive for the course subject is hidden" do
    before do
      FeatureFlag.activate(:bursaries_and_scholarships_announced)

      physics.financial_incentive_records.find_each do |financial_incentive|
        financial_incentive.update!(displayed: false)
      end

      create(
        :financial_incentive,
        :hidden,
        subject: physics,
        year: 2027,
        bursary_amount: "99999",
        early_career_payments: "88888",
        scholarship: "77777",
      )
    end

    let(:physics) { find_or_create(:secondary_subject, :physics) }
    let(:course) do
      create(:course, :with_accrediting_provider, enrichments: [enrichment], level: "secondary", subjects: [physics.reload])
    end

    it { is_expected.to have_attribute(:scholarship_amount).with_value(nil) }
    it { is_expected.to have_attribute(:bursary_amount).with_value(nil) }
    it { is_expected.to have_attribute(:has_early_career_payments).with_value(false) }
    it { is_expected.to have_attribute(:has_scholarship).with_value(false) }
  end

  context "when course sponsors visas and has a visa sponsorship application deadline" do
    let(:provider) { create(:provider) }
    let(:deadline) { (provider.recruitment_cycle.application_end_date - 1.day).end_of_day }
    let(:course) do
      create(
        :course,
        :open,
        :published,
        :can_sponsor_student_visa,
        provider:,
        visa_sponsorship_application_deadline_at: deadline,
      )
    end

    it { is_expected.to have_attribute(:visa_sponsorship_application_deadline_at).with_value(deadline.iso8601) }
  end

  it { is_expected.to have_attribute(:bursary_requirements).with_value(CourseIncentive::View.new(CourseIncentive.new(course)).bursary_requirements) }
  it { is_expected.to have_attribute(:changed_at).with_value(course.changed_at.iso8601) }
  it { is_expected.to have_attribute(:code).with_value(course.course_code) }
  it { is_expected.to have_attribute(:course_length).with_value(course.latest_published_enrichment.course_length) }
  it { is_expected.to have_attribute(:created_at).with_value(course.created_at.iso8601) }
  it { is_expected.to have_attribute(:duration_per_school).with_value(course.latest_published_enrichment.duration_per_school) }
  it { is_expected.to have_attribute(:additional_fees).with_value(course.additional_fees) }
  it { is_expected.to have_attribute(:assessment_methods).with_value(course.latest_published_enrichment.assessment_methods) }
  it { is_expected.to have_attribute(:fee_details).with_value(nil) }
  it { is_expected.to have_attribute(:fee_international).with_value(course.fee_international) }
  it { is_expected.to have_attribute(:fee_domestic).with_value(course.fee_uk_eu) }
  it { is_expected.to have_attribute(:fee_schedule).with_value(course.fee_schedule) }

  context "when the course is in a historical recruitment cycle" do
    let(:provider) { create(:provider, recruitment_cycle: find_or_create(:recruitment_cycle, year: Settings.schools_remodel_cycle_year)) }

    context "and it is published" do
      let(:course) do
        create(
          :course,
          :published,
          :with_accrediting_provider,
          provider:,
          funding: "apprenticeship",
          site_statuses: [],
        )
      end

      it "returns findable true without inspecting SiteStatus" do
        expect(course.site_statuses).to be_empty
        expect(subject).to have_attribute(:findable).with_value(true)
      end
    end

    context "and it is withdrawn" do
      let(:course) do
        create(
          :course,
          :withdrawn,
          :with_accrediting_provider,
          provider:,
          funding: "apprenticeship",
        )
      end

      it { is_expected.to have_attribute(:findable).with_value(false) }
    end
  end

  context "when the course uses the new school model" do
    let(:provider) { create(:provider, recruitment_cycle: find_or_create(:recruitment_cycle, year: Settings.schools_remodel_cycle_year + 1)) }

    context "and it is published" do
      let(:course) { create(:course, :published, :with_accrediting_provider, provider:, funding: "apprenticeship") }

      it { is_expected.to have_attribute(:findable).with_value(true) }
    end

    context "and it is not published" do
      let(:course) do
        create(
          :course,
          :with_accrediting_provider,
          :draft_enrichment,
          provider:,
          funding: "apprenticeship",
        )
      end

      it { is_expected.to have_attribute(:findable).with_value(false) }
    end
  end

  it { is_expected.to have_attribute(:funding_type).with_value("apprenticeship") }
  it { is_expected.to have_attribute(:gcse_subjects_required).with_value(%w[maths english science]) }
  it { is_expected.to have_attribute(:has_early_career_payments).with_value(false) }
  it { is_expected.to have_attribute(:financial_support).with_value(course.financial_support) }
  it { is_expected.to have_attribute(:has_scholarship).with_value(CourseIncentive.new(course).has_scholarship?) }
  it { is_expected.to have_attribute(:has_vacancies).with_value(false) }
  it { is_expected.to have_attribute(:how_school_placements_work).with_value(course.latest_published_enrichment.how_school_placements_work) }
  it { is_expected.to have_attribute(:interview_process).with_value(course.latest_published_enrichment.interview_process) }
  it { is_expected.to have_attribute(:interview_location).with_value(course.latest_published_enrichment.interview_location) }
  it { is_expected.to have_attribute(:is_send).with_value(course.is_send?) }
  it { is_expected.to have_attribute(:last_published_at).with_value(course.last_published_at.iso8601) }
  it { is_expected.to have_attribute(:level).with_value(course.level) }
  it { is_expected.to have_attribute(:name).with_value(course.name) }

  describe "open_for_applications" do
    let(:course) do
      create(
        :course,
        publication_state,
        :with_accrediting_provider,
        application_status:,
      )
    end
    let(:publication_state) { :published }
    let(:application_status) { :open }

    it { is_expected.to have_attribute(:open_for_applications).with_value(true) }

    context "when the provider has closed applications" do
      let(:application_status) { :closed }

      it { is_expected.to have_attribute(:open_for_applications).with_value(false) }
    end

    context "when the recruitment cycle has not opened applications" do
      before do
        allow(course.recruitment_cycle).to receive(:application_start_date).and_return(1.day.from_now)
      end

      it { is_expected.to have_attribute(:open_for_applications).with_value(false) }
    end

    context "when the course is a draft" do
      let(:publication_state) { :draft_enrichment }

      it { is_expected.to have_attribute(:open_for_applications).with_value(false) }
    end

    context "when the course is withdrawn" do
      let(:publication_state) { :withdrawn }

      it { is_expected.to have_attribute(:open_for_applications).with_value(false) }
    end
  end

  it { is_expected.to have_attribute(:other_requirements).with_value(course.latest_published_enrichment.other_requirements) }
  it { is_expected.to have_attribute(:personal_qualities).with_value(course.latest_published_enrichment.personal_qualities) }
  it { is_expected.to have_attribute(:placement_school_activities).with_value(course.latest_published_enrichment.placement_school_activities) }
  it { is_expected.to have_attribute(:placement_selection_criteria).with_value(course.latest_published_enrichment.placement_selection_criteria) }
  it { is_expected.to have_attribute(:program_type).with_value(course.program_type) }
  it { is_expected.to have_attribute(:qualifications).with_value(%w[qts pgce]) }
  it { is_expected.to have_attribute(:required_qualifications).with_value(course.latest_published_enrichment.required_qualifications) }
  it { is_expected.to have_attribute(:required_qualifications_english).with_value("must_have_qualification_at_application_time") }
  it { is_expected.to have_attribute(:required_qualifications_maths).with_value("must_have_qualification_at_application_time") }
  it { is_expected.to have_attribute(:required_qualifications_science).with_value("must_have_qualification_at_application_time") }
  it { is_expected.to have_attribute(:running).with_value(false) }
  it { is_expected.to have_attribute(:salary_details).with_value(course.latest_published_enrichment.salary_details) }
  it { is_expected.to have_attribute(:salary_fee_details).with_value(course.latest_published_enrichment.salary_fee_details) }
  it { is_expected.to have_attribute(:scholarship_amount).with_value(nil) }
  it { is_expected.to have_attribute(:support_and_mentorship).with_value(course.latest_published_enrichment.support_and_mentorship) }
  it { is_expected.to have_attribute(:theoretical_training_activities).with_value(course.latest_published_enrichment.theoretical_training_activities) }
  it { is_expected.to have_attribute(:theoretical_training_duration).with_value(course.latest_published_enrichment.theoretical_training_duration) }
  it { is_expected.to have_attribute(:theoretical_training_location).with_value(course.latest_published_enrichment.theoretical_training_location) }
  it { is_expected.to have_attribute(:can_sponsor_skilled_worker_visa) }
  it { is_expected.to have_attribute(:can_sponsor_student_visa) }
  it { is_expected.to have_attribute(:campaign_name) }
  it { is_expected.to have_attribute(:application_status) }
  it { is_expected.to have_attribute(:training_route) }
  it { is_expected.to have_attribute(:degree_type) }
  it { is_expected.to have_attribute(:visa_sponsorship_application_deadline_at).with_value(nil) }

  context "when bursary amount is present" do
    before { FeatureFlag.activate(:bursaries_and_scholarships_announced) }

    let(:course) { create(:course, :with_accrediting_provider, :secondary, enrichments: [enrichment], subjects: [find_or_create(:secondary_subject, :classics)]) }

    it { is_expected.to have_attribute(:bursary_amount).with_value("10000") }
  end

  it { is_expected.to have_attribute(:start_date).with_value("September #{course.provider.recruitment_cycle.year}") }
  it { is_expected.to have_attribute(:state).with_value("published") }
  it { is_expected.to have_attribute(:study_mode).with_value("full_time") }
  it { is_expected.to have_attribute(:summary).with_value("QTS with PGCE full time teaching apprenticeship") }
  it { is_expected.to have_attribute(:subject_codes).with_value(%w[00]) }

  it { is_expected.to have_attribute(:degree_grade).with_value(course.degree_grade) }
  it { is_expected.to have_attribute(:degree_subject_requirements).with_value(course.degree_subject_requirements) }
  it { is_expected.to have_attribute(:accept_pending_gcse).with_value(course.accept_pending_gcse) }
  it { is_expected.to have_attribute(:accept_gcse_equivalency).with_value(course.accept_gcse_equivalency) }
  it { is_expected.to have_attribute(:accept_english_gcse_equivalency).with_value(course.accept_english_gcse_equivalency) }
  it { is_expected.to have_attribute(:accept_maths_gcse_equivalency).with_value(course.accept_maths_gcse_equivalency) }
  it { is_expected.to have_attribute(:accept_science_gcse_equivalency).with_value(course.accept_science_gcse_equivalency) }
  it { is_expected.to have_attribute(:additional_gcse_equivalencies).with_value(course.additional_gcse_equivalencies) }

  context "when school experience information is present in the 2027 cycle or later" do
    let(:course) do
      create(
        :course,
        :with_accrediting_provider,
        :salary,
        enrichments: [enrichment],
        provider: create(:provider, recruitment_cycle: find_or_create(:recruitment_cycle, year: 2027)),
      )
    end

    before do
      course.update_columns(
        school_experience_required: true,
        school_experience_required_content: "At least 2 weeks observing lessons.",
      )
    end

    it { is_expected.to have_attribute(:school_experience_required).with_value(true) }
    it { is_expected.to have_attribute(:school_experience_required_content).with_value("At least 2 weeks observing lessons.") }
  end

  context "when school experience information is present before the 2027 cycle" do
    let(:course) do
      create(
        :course,
        :with_accrediting_provider,
        :salary,
        enrichments: [enrichment],
        provider: create(:provider, recruitment_cycle: find_or_create(:recruitment_cycle, year: 2026)),
      )
    end

    before do
      course.update_columns(
        school_experience_required: true,
        school_experience_required_content: "At least 2 weeks observing lessons.",
      )
    end

    it { is_expected.not_to have_attribute(:school_experience_required) }
    it { is_expected.not_to have_attribute(:school_experience_required_content) }
  end

  context "when the course has never been published" do
    let(:enrichment) { build(:course_enrichment, :initial_draft) }

    it { is_expected.to have_attribute(:fee_domestic).with_value(nil) }
    it { is_expected.to have_attribute(:fee_international).with_value(nil) }
    it { is_expected.to have_attribute(:fee_schedule).with_value(nil) }
    it { is_expected.to have_attribute(:additional_fees).with_value(nil) }
    it { is_expected.to have_attribute(:financial_support).with_value(nil) }
  end

  context "when the latest published enrichment is version 1" do
    let(:enrichment) do
      build(
        :course_enrichment,
        :published,
        :v1,
        about_course: "Legacy about course",
        how_school_placements_work: "Legacy how school placements work",
      )
    end

    before { course.update_columns(fee_details: "Legacy fee details") }

    it { is_expected.to have_attribute(:about_course).with_value(enrichment.about_course) }

    it { is_expected.to have_attribute(:fee_details).with_value("Legacy fee details") }
    it { is_expected.to have_attribute(:how_school_placements_work).with_value(enrichment.how_school_placements_work) }
  end
end
