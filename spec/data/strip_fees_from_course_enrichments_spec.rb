# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261210155056_strip_fees_from_course_enrichments")

describe StripFeesFromCourseEnrichments do
  def add_json(enrichment, json)
    CourseEnrichment.where(id: enrichment.id).update_all(["json_data = json_data || ?::jsonb", json.to_json])
  end

  it "commits each batch on its own" do
    expect(described_class.disable_ddl_transaction).to be(true)
  end

  it "removes the fee keys and keeps the rest of the content" do
    enrichment = create(:course_enrichment, :published, salary_fee_details: "DBS check")
    original_json = enrichment.reload.json_data
    add_json(
      enrichment,
      "FeeUkEu" => 9250,
      "FeeInternational" => 15_000,
      "FeeSchedule" => "Termly",
      "AdditionalFees" => "Uniform",
      "FinancialSupport" => "Bursaries",
      "FeeDetails" => "Legacy details",
    )

    described_class.new.up

    expect(enrichment.reload.json_data).to eq(original_json)
  end

  it "leaves the course fees and timestamps alone" do
    course = create(:course, fee_uk_eu: 9535, fee_international: 17_000, fee_schedule: "Termly",
                             additional_fees: "Books", financial_support: "Bursary", fee_details: "Legacy")
    enrichment = create(:course_enrichment, :published, course:)
    add_json(enrichment, "FeeUkEu" => 9250, "FeeSchedule" => "Monthly")
    updated_at = enrichment.reload.updated_at
    course_attributes = course.reload.attributes

    described_class.new.up

    expect(enrichment.reload.updated_at).to eq(updated_at)
    expect(course.reload.attributes).to eq(course_attributes)
  end

  it "can retry across batches with some rows already stripped" do
    stub_const("StripFeesFromCourseEnrichments::BATCH_SIZE", 1)
    first = create(:course_enrichment, :published)
    second = create(:course_enrichment, :draft)
    add_json(first, "FeeUkEu" => 9250)
    add_json(second, "FeeInternational" => nil)

    described_class.new.up

    expect(first.reload.json_data).not_to have_key("FeeUkEu")
    expect(second.reload.json_data).not_to have_key("FeeInternational")

    add_json(second, "FeeDetails" => "Added after the first pass")
    described_class.new.up

    expect(second.reload.json_data).not_to have_key("FeeDetails")
    expect { described_class.new.up }.not_to(change { [first.reload.json_data, second.reload.json_data] })
  end

  it "does nothing when there are no enrichments" do
    expect { described_class.new.up }.not_to raise_error
  end
end
