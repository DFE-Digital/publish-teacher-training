# frozen_string_literal: true

class BackfillCourseFees < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  BATCH_SIZE = 5_000

  # The latest enrichment is the one Publish edits, so it wins over an older
  # published one. Fee amounts that are not plain numbers become NULL rather
  # than failing the cast.
  LATEST_FEES_SQL = <<~SQL.squish
    SELECT DISTINCT ON (course_id)
      course_id,
      CASE WHEN trim(json_data->>'FeeUkEu') ~ '^\\d{1,9}(\\.\\d+)?$'
        THEN trunc(trim(json_data->>'FeeUkEu')::numeric)::integer END AS fee_uk_eu,
      CASE WHEN trim(json_data->>'FeeInternational') ~ '^\\d{1,9}(\\.\\d+)?$'
        THEN trunc(trim(json_data->>'FeeInternational')::numeric)::integer END AS fee_international,
      json_data->>'FeeSchedule' AS fee_schedule,
      json_data->>'AdditionalFees' AS additional_fees,
      json_data->>'FinancialSupport' AS financial_support,
      json_data->>'FeeDetails' AS fee_details,
      json_data->>'FeeUkEu' AS raw_fee_uk_eu,
      json_data->>'FeeInternational' AS raw_fee_international
    FROM course_enrichment
    WHERE course_id BETWEEN :from AND :to
    ORDER BY course_id, created_at DESC, id DESC
  SQL

  def up
    min_id, max_id = Course.pick(Arel.sql("MIN(id)"), Arel.sql("MAX(id)"))
    return if min_id.nil?

    (min_id..max_id).step(BATCH_SIZE) do |from|
      backfill(from:, to: from + BATCH_SIZE - 1)
    end

    report_unparseable_fees(min_id, max_id)
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

private

  # Raw SQL so the course rows keep their changed_at; bumping it would make
  # every API consumer resync every course.
  #
  # The course rows are locked in their own statement first. Otherwise the
  # UPDATE reads enrichments from a snapshot taken before it waits on a row an
  # enrichment save has locked, and writes the old fees over the synced ones.
  def backfill(from:, to:)
    Course.transaction do
      Course.connection.exec_query(Course.sanitize_sql_array([<<~SQL.squish, { from:, to: }]))
        SELECT id FROM course WHERE id BETWEEN :from AND :to ORDER BY id FOR UPDATE
      SQL

      Course.connection.exec_update(Course.sanitize_sql_array([<<~SQL.squish, { from:, to: }]))
        UPDATE course
        SET fee_uk_eu = latest.fee_uk_eu,
            fee_international = latest.fee_international,
            fee_schedule = latest.fee_schedule,
            additional_fees = latest.additional_fees,
            financial_support = latest.financial_support,
            fee_details = latest.fee_details
        FROM (#{LATEST_FEES_SQL}) latest
        WHERE course.id = latest.course_id
      SQL
    end
  end

  def report_unparseable_fees(min_id, max_id)
    course_ids = Course.connection.select_values(Course.sanitize_sql_array([<<~SQL.squish, { from: min_id, to: max_id }]))
      SELECT latest.course_id
      FROM (#{LATEST_FEES_SQL}) latest
      WHERE (NULLIF(trim(latest.raw_fee_uk_eu), '') IS NOT NULL AND latest.fee_uk_eu IS NULL)
         OR (NULLIF(trim(latest.raw_fee_international), '') IS NOT NULL AND latest.fee_international IS NULL)
    SQL

    return if course_ids.empty?

    Rails.logger.warn("BackfillCourseFees: #{course_ids.size} courses had fees that are not numbers: #{course_ids.join(', ')}")
  end
end
