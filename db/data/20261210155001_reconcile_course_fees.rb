# frozen_string_literal: true

require_relative "20261210121709_backfill_course_fees"

# Runs the fee backfill a second time. Replicas still on the old code during the
# first backfill's rollout could save enrichment fees without syncing them to the
# course, so this picks those up before reads switch to the course columns.
class ReconcileCourseFees < BackfillCourseFees
  # Not inherited from BackfillCourseFees; without it every batch's locks are
  # held until the whole run finishes.
  disable_ddl_transaction!
end
