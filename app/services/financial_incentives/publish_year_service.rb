# frozen_string_literal: true

module FinancialIncentives
  # Makes one financial incentive year visible for active subjects.
  #
  # The public Find/API read paths use each subject's displayed incentive. This
  # service therefore flips visibility for the whole selected year in one
  # transaction: existing displayed records for active subjects are hidden, then
  # the selected year's records are marked displayed. Active subjects without a
  # record for the selected year (for example a newly added subject) simply have
  # no financial incentive once the year is published. Discontinued subjects are
  # intentionally outside the default scope.
  class PublishYearService
    include ServicePattern

    # @param year [Integer, String] target financial incentive year to publish
    # @param subject_scope [ActiveRecord::Relation<Subject>] subjects whose displayed incentives should be switched
    # @param financial_incentive [Class] injectable FinancialIncentive model for persistence
    def initialize(year:, subject_scope: Subject.active, financial_incentive: FinancialIncentive)
      @year = year.to_i
      @subject_scope = subject_scope
      @financial_incentive = financial_incentive
    end

    # @return [void]
    def call
      current_time = Time.current

      @financial_incentive.transaction do
        @financial_incentive.where(subject_id: active_subject_ids, displayed: true).update_all(displayed: false, updated_at: current_time)
        target_year_incentives.update_all(displayed: true, updated_at: current_time)
      end
    end

  private

    def target_year_incentives
      @financial_incentive.for_year(@year).where(subject_id: active_subject_ids)
    end

    def active_subject_ids
      @active_subject_ids ||= @subject_scope.select(:id)
    end
  end
end
