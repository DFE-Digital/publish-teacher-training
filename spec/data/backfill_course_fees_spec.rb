# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261210121709_backfill_course_fees")

describe BackfillCourseFees do
  let(:fee_columns) { Course::FEE_ATTRIBUTES.map(&:to_s) }

  def run_backfill
    Course.update_all(Course::FEE_ATTRIBUTES.index_with(nil))
    described_class.new.up
  end

  def fees_for(course)
    course.reload.attributes.slice(*fee_columns)
  end

  def create_enrichment(*traits, course:, fees: {}, **attributes)
    enrichment = create(:course_enrichment, *traits, course:, **attributes)
    store_keys = {
      fee_uk_eu: "FeeUkEu",
      fee_international: "FeeInternational",
      fee_schedule: "FeeSchedule",
      additional_fees: "AdditionalFees",
      financial_support: "FinancialSupport",
      fee_details: "FeeDetails",
    }
    json = fees.transform_keys { |key| store_keys.fetch(key) }
    CourseEnrichment.where(id: enrichment.id).update_all(["json_data = json_data || ?::jsonb", json.to_json])
    enrichment
  end

  it "takes the fees from a newer draft over the published enrichment" do
    course = create(:course)
    create_enrichment(:published, course:, created_at: 2.days.ago, fees: { fee_uk_eu: 9000, fee_schedule: "Published" })
    create_enrichment(:subsequent_draft, course:, fees: { fee_uk_eu: 9535, fee_schedule: "Draft" })

    run_backfill

    expect(fees_for(course)).to include("fee_uk_eu" => 9535, "fee_schedule" => "Draft")
  end

  it "copies every fee field from a published enrichment" do
    course = create(:course)
    create_enrichment(
      :published,
      :v1,
      course:,
      fees: {
        fee_uk_eu: 9250,
        fee_international: 15_000,
        fee_schedule: "Termly",
        additional_fees: "Uniform",
        financial_support: "Bursaries",
        fee_details: "Legacy details",
      },
    )

    run_backfill

    expect(fees_for(course)).to eq(
      "fee_uk_eu" => 9250,
      "fee_international" => 15_000,
      "fee_schedule" => "Termly",
      "additional_fees" => "Uniform",
      "financial_support" => "Bursaries",
      "fee_details" => "Legacy details",
    )
  end

  it "takes the fees from the latest enrichment when it is rolled over or withdrawn" do
    rolled_over_course = create(:course)
    create_enrichment(:rolled_over, course: rolled_over_course, fees: { fee_uk_eu: 1000 })
    withdrawn_course = create(:course)
    create_enrichment(:withdrawn, course: withdrawn_course, fees: { fee_uk_eu: 2000 })

    run_backfill

    expect(fees_for(rolled_over_course)).to include("fee_uk_eu" => 1000)
    expect(fees_for(withdrawn_course)).to include("fee_uk_eu" => 2000)
  end

  it "backfills discarded courses" do
    course = create(:course)
    create_enrichment(course:, fees: { fee_uk_eu: 9535 })
    course.discard

    run_backfill

    expect(fees_for(course)).to include("fee_uk_eu" => 9535)
  end

  it "leaves the fees empty when the course has no enrichment" do
    course = create(:course)

    run_backfill

    expect(fees_for(course).values).to all(be_nil)
  end

  it "keeps the changed_at of every course" do
    course = create(:course)
    create_enrichment(:published, course:, fees: { fee_uk_eu: 9535 })
    changed_at = course.reload.changed_at

    run_backfill

    expect(course.reload.changed_at).to eq(changed_at)
  end

  it "truncates decimal amounts and leaves unparseable amounts empty" do
    decimal_course = create(:course)
    create_enrichment(:published, course: decimal_course, fees: { fee_uk_eu: "9250.75", fee_international: 15_000 })
    junk_course = create(:course)
    create_enrichment(:published, course: junk_course, fees: { fee_uk_eu: "£9,250", fee_international: "" })
    allow(Rails.logger).to receive(:warn)

    run_backfill

    expect(fees_for(decimal_course)).to include("fee_uk_eu" => 9250, "fee_international" => 15_000)
    expect(fees_for(junk_course)).to include("fee_uk_eu" => nil, "fee_international" => nil)
    expect(Rails.logger).to have_received(:warn).with(/1 courses had fees that are not numbers: #{junk_course.id}/)
  end
end
