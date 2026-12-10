# frozen_string_literal: true

class StripFeesFromCourseEnrichments < ActiveRecord::Migration[8.1]
  BATCH_SIZE = 5_000
  FEE_KEYS = %w[FeeUkEu FeeInternational FeeSchedule AdditionalFees FinancialSupport FeeDetails].freeze

  # update_all skips callbacks, so enrichments keep their updated_at and the
  # courses keep their changed_at.
  def up
    min_id, max_id = CourseEnrichment.pick(Arel.sql("MIN(id)"), Arel.sql("MAX(id)"))
    return if min_id.nil?

    keys = CourseEnrichment.connection.quote("{#{FEE_KEYS.join(',')}}")

    (min_id..max_id).step(BATCH_SIZE) do |from|
      CourseEnrichment
        .where(id: from..(from + BATCH_SIZE - 1))
        .where("json_data ?| #{keys}::text[]")
        .update_all("json_data = json_data - #{keys}::text[]")
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
