# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/data/20261210155001_reconcile_course_fees")

describe ReconcileCourseFees do
  it "overwrites stale course fees with the latest enrichment's" do
    course = create(:course, fee_uk_eu: 9000, fee_schedule: "Stale")
    enrichment = create(:course_enrichment, :published, course:)
    CourseEnrichment.where(id: enrichment.id).update_all(
      "json_data = json_data || '{\"FeeUkEu\": 9535, \"FeeSchedule\": \"Termly\"}'::jsonb",
    )

    described_class.new.up

    expect(course.reload).to have_attributes(fee_uk_eu: 9535, fee_schedule: "Termly")
  end

  it "commits each batch on its own" do
    expect(described_class.disable_ddl_transaction).to be(true)
  end
end
