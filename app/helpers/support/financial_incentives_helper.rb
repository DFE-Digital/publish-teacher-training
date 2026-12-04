# frozen_string_literal: true

module Support
  module FinancialIncentivesHelper
    STATUS_COLOURS = {
      hidden: "grey",
      missing: "red",
      visible: "green",
    }.freeze

    def financial_incentive_amount(amount, blank: "")
      amount.present? ? number_to_currency(amount.to_i, precision: 0) : blank
    end

    def financial_incentive_yes_no(value)
      key = value ? :yes : :no

      t(".values.#{key}")
    end

    def financial_incentive_status_tag(financial_incentive)
      status = financial_incentive_status(financial_incentive)

      govuk_tag(text: t(".statuses.#{status}"), colour: STATUS_COLOURS.fetch(status))
    end

    def financial_incentive_mixed_statuses?(financial_incentives_by_subject_id, subjects)
      subjects
        .map { |subject| financial_incentive_status(financial_incentives_by_subject_id[subject.id]) }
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
      return :missing if financial_incentive.blank?

      financial_incentive.displayed? ? :visible : :hidden
    end
  end
end
