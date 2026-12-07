# frozen_string_literal: true

module Support
  module FinancialIncentivesHelper
    STATUS_COLOURS = {
      hidden: "grey",
      visible: "green",
    }.freeze

    def financial_incentive_amount(amount, blank: "")
      amount.present? ? number_to_currency(amount.to_i, precision: 0) : blank
    end

    def financial_incentive_yes_no(value)
      key = value ? :yes : :no

      t(".values.#{key}")
    end

    # Rows without funding keep their eligibility columns blank rather than
    # showing "No" for every column. A "Yes" is always shown.
    def financial_incentive_flag(financial_incentive, attribute)
      return "" if financial_incentive.blank?

      value = financial_incentive.public_send(:"#{attribute}?")
      return "" if !value && !financial_incentive_funded?(financial_incentive)

      financial_incentive_yes_no(value)
    end

    def financial_incentive_status_tag(financial_incentive)
      return "" if financial_incentive.blank?

      status = financial_incentive_status(financial_incentive)

      govuk_tag(text: t(".statuses.#{status}"), colour: STATUS_COLOURS.fetch(status))
    end

    # Subjects without an incentive for the year have no status, so only rows
    # that exist count towards deciding whether the Status column is needed.
    def financial_incentive_mixed_statuses?(financial_incentives_by_subject_id, subjects)
      subjects
        .filter_map { |subject| financial_incentives_by_subject_id[subject.id] }
        .map { |financial_incentive| financial_incentive_status(financial_incentive) }
        .uniq
        .size > 1
    end

    def financial_incentive_year_editable?(year)
      year.to_i >= FinancialIncentive.current_year
    end

    def financial_incentive_year_published?(year)
      FinancialIncentive.for_year(year).displayed.exists?
    end

    def financial_incentive_cycle_heading(year)
      key = year == FinancialIncentive.current_year ? :cycle_heading_current : :cycle_heading

      t(".#{key}", year_range: FinancialIncentive.year_range(year))
    end

    def financial_incentive_year_label(year)
      label = FinancialIncentive.year_range(year)
      return label unless year == FinancialIncentive.current_year

      "#{label} - current"
    end

  private

    def financial_incentive_status(financial_incentive)
      financial_incentive.displayed? ? :visible : :hidden
    end

    def financial_incentive_funded?(financial_incentive)
      financial_incentive.bursary_amount.present? ||
        financial_incentive.scholarship.present? ||
        financial_incentive.early_career_payments.present?
    end
  end
end
