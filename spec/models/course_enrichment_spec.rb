# frozen_string_literal: true

require "rails_helper"

RSpec.describe CourseEnrichment do
  describe "auditing" do
    it { is_expected.to be_audited.only(:status).associated_with(:course) }
  end

  describe "associations" do
    it { is_expected.to have_one(:provider) }
    it { is_expected.to belong_to(:course) }
  end

  describe "defaults" do
    it "defaults version to 2" do
      expect(build(:course_enrichment).version).to eq 2
    end
  end

  describe "overwrites default version" do
    it "can be set to 2" do
      expect(build(:course_enrichment).version).to eq 2
    end

    it "can be set to 1" do
      expect(build(:course_enrichment, :v1).version).to eq 1
    end
  end

  #
  # Versioned fields
  #
  it_behaves_like "versioned_presence_field",
                  field: :interview_process,
                  required_in: { 1 => false, 2 => false },
                  word_limit: [nil, 200]

  it_behaves_like "versioned_presence_field",
                  field: :placement_selection_criteria,
                  required_in: { 1 => false, 2 => true },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :duration_per_school,
                  required_in: { 1 => false, 2 => true },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :theoretical_training_location,
                  required_in: { 1 => false, 2 => false },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :theoretical_training_duration,
                  required_in: { 1 => false, 2 => false },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :placement_school_activities,
                  required_in: { 1 => false, 2 => true },
                  word_limit: 150

  it_behaves_like "versioned_presence_field",
                  field: :support_and_mentorship,
                  required_in: { 1 => false, 2 => false },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :theoretical_training_activities,
                  required_in: { 1 => false, 2 => true },
                  word_limit: 150

  it_behaves_like "versioned_presence_field",
                  field: :assessment_methods,
                  required_in: { 1 => false, 2 => false },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :interview_location,
                  required_in: { 1 => false, 2 => false }

  # Check provider fields
  it_behaves_like "versioned_presence_field",
                  field: :provider_train_with_disability,
                  required_in: { 1 => false, 2 => true },
                  word_limit: 250
  it_behaves_like "versioned_presence_field",
                  field: :provider_about_us,
                  required_in: { 1 => false, 2 => true },
                  word_limit: 100
  it_behaves_like "versioned_presence_field",
                  field: :provider_value_proposition,
                  required_in: { 1 => false, 2 => true },
                  word_limit: 100

  # Fields required for all versions
  #
  describe "course_length" do
    subject(:record) { build(:course_enrichment, course_length:) }

    let(:course_length) { "1 year" }

    context "nil" do
      let(:course_length) { nil }

      it { is_expected.to be_valid } # draft
      it { is_expected.not_to be_valid(:publish) }
    end
  end

  #
  # Conditional fee fields (fee-based only)
  #
  # fee_conditional = ->(rec) { rec.course.funding_type == "fee" } removed this functionality, can be added below to the shared example if needed
  # Conditional logic is implemented on the shared example, however I have not added it here as the fields.
  it_behaves_like "versioned_presence_field",
                  field: :fee_schedule,
                  required_in: { 1 => false, 2 => false },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :additional_fees,
                  required_in: { 1 => false, 2 => false },
                  word_limit: 50

  it_behaves_like "versioned_presence_field",
                  field: :financial_support,
                  required_in: { 1 => false, 2 => false },
                  word_limit: [250, 50]

  #
  # Salary fee details (jsonb accessor, no validation yet)
  #
  describe "salary_fee_details" do
    it "is allowed to be nil" do
      expect(build(:course_enrichment, salary_fee_details: nil)).to be_valid
    end

    it "persists the value under the SalaryFeeDetails store key" do
      enrichment = create(:course_enrichment, salary_fee_details: "Some fees text")

      expect(enrichment.reload.salary_fee_details).to eq("Some fees text")
      expect(enrichment.json_data).to include("SalaryFeeDetails" => "Some fees text")
    end

    it "has a maximum worrd count of 100" do
      expect(build(:course_enrichment, salary_fee_details: "a " * 101)).to be_invalid
      expect(build(:course_enrichment, salary_fee_details: "a " * 100)).to be_valid
    end
  end

  #
  # Salary details (jsonb accessor, no validation yet)
  #
  describe "salary_details" do
    subject(:enrichment) { build(:course_enrichment, :with_salary_based_course, salary_details: nil) }

    context "before 2027 recruitment cycle", travel: mid_cycle(2026) do
      it { is_expected.not_to be_valid(:publish) }
    end

    context "after 2026 recruitment cycle", travel: mid_cycle(2027) do
      it { is_expected.to be_valid(:publish) }
    end
  end

  #
  # Existing specs we already had
  #
  describe "live edits to published enrichments" do
    subject(:record) do
      create(
        :course_enrichment,
        :published,
        last_published_timestamp_utc: 1.day.ago,
        theoretical_training_activities: "Old content",
      )
    end

    it "refreshes last_published_timestamp_utc when content changes" do
      record.update!(theoretical_training_activities: "Updated content")

      expect(record.reload.last_published_timestamp_utc).to be_within(5.seconds).of(Time.zone.now)
    end

    it "does not refresh last_published_timestamp_utc when only metadata changes" do
      previous_timestamp = record.last_published_timestamp_utc

      record.update!(updated_by_user_id: create(:user).id)

      expect(record.reload.last_published_timestamp_utc).to be_within(1.second).of(previous_timestamp)
    end

    it "does not refresh last_published_timestamp_utc when reassigned to another course" do
      previous_timestamp = record.last_published_timestamp_utc
      other_course = create(:course)

      record.update!(course: other_course)

      expect(record.reload.last_published_timestamp_utc).to be_within(1.second).of(previous_timestamp)
    end
  end

  describe "#publish" do
    let(:user) { create(:user) }

    context "validates version 1 enrichment and fails to publish" do
      subject(:record) { create(:course_enrichment, :v1, course:) }

      let(:course) { create(:course) }

      it "is not valid to publish v2" do
        record.update!(version: 2, placement_school_activities: nil)
        expect(record).not_to be_valid(:publish)
        expect(record.errors[:placement_school_activities]).to include("^Enter what trainees will do on school placements")
        expect(record.reload).to be_draft
      end
    end

    context "initial draft" do
      subject(:record) { create(:course_enrichment, :initial_draft, created_at: 1.day.ago, updated_at: 20.minutes.ago) }

      before { record.publish(user) }

      it { is_expected.to be_published }
      its(:updated_by_user_id) { is_expected.to eq user.id }
      its(:updated_at) { is_expected.to be_within(1.second).of Time.current.utc }
      its(:last_published_timestamp_utc) { is_expected.to be_within(1.second).of Time.current.utc }
    end

    context "subsequent draft" do
      subject(:record) { create(:course_enrichment, :subsequent_draft, created_at: 1.day.ago, updated_at: 20.minutes.ago) }

      before { record.publish(user) }

      it { is_expected.to be_published }
      its(:updated_by_user_id) { is_expected.to eq user.id }
      its(:updated_at) { is_expected.to be_within(1.second).of Time.current.utc }
      its(:last_published_timestamp_utc) { is_expected.to be_within(1.second).of Time.current.utc }
    end
  end

  describe "#has_been_published_before?" do
    it "is false for an initial draft" do
      expect(create(:course_enrichment, :initial_draft)).not_to have_been_published_before
    end

    it "is true for published items" do
      expect(create(:course_enrichment, :published)).to have_been_published_before
    end

    it "is true for subsequent drafts" do
      expect(create(:course_enrichment, :subsequent_draft)).to have_been_published_before
    end
  end

  describe ".most_recent" do
    let!(:older) { create(:course_enrichment, :published, created_at: 1.day.ago) }
    let!(:newer) { create(:course_enrichment, :published) }

    it "orders by created_at desc" do
      expect(described_class.most_recent).to eq [newer, older]
    end
  end

  describe "#unpublish" do
    subject(:record) { create(:course_enrichment, :published, last_published_timestamp_utc: timestamp, course:) }

    let(:provider) { create(:provider) }
    let(:course)   { create(:course, provider:) }
    let(:timestamp) { Time.utc(2017, 1, 1) }

    it "to initial draft resets last_published_timestamp_utc" do
      expect { record.unpublish(initial_draft: true) }.to change { record.reload.last_published_timestamp_utc }
        .from(timestamp).to(nil)
    end

    it "to subsequent draft keeps last_published_timestamp_utc" do
      expect { record.unpublish(initial_draft: false) }.not_to(change { record.reload.last_published_timestamp_utc })
    end
  end

  describe "#withdraw" do
    it "sets status to withdrawn" do
      enrichment = create(:course_enrichment, :published)
      enrichment.withdraw
      expect(enrichment.status).to eq("withdrawn")
    end
  end

  describe "syncing fees to the course" do
    let(:course) { create(:course) }
    let(:fees) do
      {
        "fee_uk_eu" => 9535,
        "fee_international" => 17_000,
        "fee_schedule" => "Termly",
        "additional_fees" => "Uniform",
        "financial_support" => "Bursaries",
        "fee_details" => "Legacy details",
      }
    end

    def course_fees
      course.reload.attributes.slice(*CourseEnrichment::FEE_ATTRIBUTES.map(&:to_s))
    end

    it "copies the fees to the course when the enrichment is created" do
      create(:course_enrichment, course:, **fees)

      expect(course_fees).to eq(fees)
    end

    it "copies changed fees to the course from the latest enrichment" do
      enrichment = create(:course_enrichment, :published, course:)

      enrichment.update!(fee_uk_eu: 1000, fee_schedule: nil)

      expect(course_fees).to include("fee_uk_eu" => 1000, "fee_schedule" => nil)
    end

    it "ignores changes to an older enrichment" do
      older = create(:course_enrichment, :published, course:, created_at: 1.day.ago)
      create(:course_enrichment, course:, **fees)

      older.update!(fee_uk_eu: 1)

      expect(course_fees).to eq(fees)
    end

    it "copies the fees to the new course when an enrichment is rolled over" do
      enrichment = create(:course_enrichment, :published, course:, **fees)
      new_course = create(:course)

      Enrichments::CopyToCourseService.new.execute(enrichment:, new_course:)

      expect(new_course.reload.attributes.slice(*fees.keys)).to eq(fees)
    end
  end
end
