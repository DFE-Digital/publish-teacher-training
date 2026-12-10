# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261210155056_strip_fees_from_course_enrichments")

describe StripFeesFromCourseEnrichments do
  def add_json(enrichment, json)
    CourseEnrichment.where(id: enrichment.id).update_all(["json_data = json_data || ?::jsonb", json.to_json])
  end

  it "removes the fee keys and keeps the rest of the content" do
    enrichment = create(:course_enrichment, :published, interview_process: "A short interview")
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

    json_data = enrichment.reload.json_data
    expect(json_data.keys).not_to include(*described_class::FEE_KEYS)
    expect(json_data).to include("InterviewProcess" => "A short interview")
  end

  it "leaves updated_at and the course's changed_at alone" do
    enrichment = create(:course_enrichment, :published)
    add_json(enrichment, "FeeUkEu" => 9250)
    updated_at = enrichment.reload.updated_at
    changed_at = enrichment.course.reload.changed_at

    described_class.new.up

    expect(enrichment.reload.updated_at).to eq(updated_at)
    expect(enrichment.course.reload.changed_at).to eq(changed_at)
  end

  it "does nothing when there are no enrichments" do
    expect { described_class.new.up }.not_to raise_error
  end
end
