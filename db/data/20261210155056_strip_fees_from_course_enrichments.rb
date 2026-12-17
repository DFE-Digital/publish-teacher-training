# frozen_string_literal: true

class StripFeesFromCourseEnrichments < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  BATCH_SIZE = 5_000
  FEE_KEYS = %w[FeeUkEu FeeInternational FeeSchedule AdditionalFees FinancialSupport FeeDetails].freeze

  # Run after all processes have stopped copying course fees into enrichment JSON.
  # Only touch rows that still have keys, so interrupted batches can be retried.
  def up
    keys = CourseEnrichment.connection.quote("{#{FEE_KEYS.join(',')}}")
    total = 0

    CourseEnrichment.unscoped.in_batches(of: BATCH_SIZE) do |batch|
      total += batch.where("json_data ?| #{keys}::text[]")
                    .update_all("json_data = json_data - #{keys}::text[]")
    end

    say "Removed fee keys from #{total} course enrichments"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
