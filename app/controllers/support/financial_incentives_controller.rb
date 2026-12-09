# frozen_string_literal: true

module Support
  class FinancialIncentivesController < ApplicationController
    before_action :set_year, except: :index
    before_action :redirect_unless_year_allowed, only: :show
    before_action :set_financial_incentive, only: %i[edit update]
    before_action :redirect_to_existing_financial_incentive, only: %i[new create]

    def index
      @years = landing_years
      @create_year = create_target_year
    end

    def show
      @subjects = subjects
      @financial_incentives_by_subject_id = financial_incentives_by_subject_id
      @financial_incentives = financial_incentives
    end

    def create_year
      ::FinancialIncentives::CreateYearService.call(year:)

      redirect_to_year(
        success: {
          title: t(".success.title", year_range: FinancialIncentive.year_range(year)),
          body: t(".success.body"),
        },
      )
    rescue ::FinancialIncentives::CreateYearService::YearAlreadyExistsError
      redirect_to_year(warning: t(".already_exists", year:))
    end

    def confirm_publish
      @year_range = FinancialIncentive.year_range(year)
    end

    def publish
      ::FinancialIncentives::PublishYearService.call(year:)

      redirect_to_year(success: publish_success_flash)
    end

    def new
      @financial_incentive = build_financial_incentive
    end

    def create
      @financial_incentive = build_financial_incentive(financial_incentive_params)

      if financial_incentive.invalid?
        render :new, status: :unprocessable_entity
      else
        save_new_financial_incentive
        redirect_to_year(success: t(".success", subject_name: financial_incentive.subject.subject_name))
      end
    end

    def edit
      @year = financial_incentive.year
    end

    def update
      financial_incentive.assign_attributes(financial_incentive_params)
      @year = financial_incentive.year

      if financial_incentive.invalid?
        render :edit, status: :unprocessable_entity
      elsif visible_update_needs_confirmation?
        render :confirm_update
      else
        financial_incentive.save!
        redirect_to_year(update_success_flash)
      end
    end

  private

    attr_reader :financial_incentive, :year

    def subjects
      @subjects ||= Subject.active.order(:subject_name)
    end

    def financial_incentives_by_subject_id
      @financial_incentives_by_subject_id ||= FinancialIncentive
        .for_year(@year)
        .where(subject_id: subjects.select(:id))
        .includes(:subject)
        .index_by(&:subject_id)
    end

    def financial_incentives
      @financial_incentives ||= financial_incentives_by_subject_id.values
    end

    def set_year
      @year = selected_year
    end

    def redirect_unless_year_allowed
      return if allowed_years.include?(parsed_requested_year)

      redirect_to support_financial_incentives_path
    end

    def set_financial_incentive
      @financial_incentive = FinancialIncentive.includes(:subject).find(params[:id])
    end

    def redirect_to_existing_financial_incentive
      existing = FinancialIncentive.find_by(subject: new_subject, year: @year)
      return if existing.blank?

      redirect_to edit_support_financial_incentive_path(existing, year: @year)
    end

    def new_subject
      @new_subject ||= Subject.active.find(params[:subject_id])
    end

    def build_financial_incentive(attributes = {})
      FinancialIncentive.new(
        FinancialIncentive::DEFAULT_ATTRIBUTES.merge(attributes).merge(
          subject: new_subject,
          year: @year,
          displayed: false,
        ),
      )
    end

    # A subject added to a year that is already published should show alongside
    # the rest of that year, so it is displayed straight away.
    def save_new_financial_incentive
      year_published = FinancialIncentive.for_year(@year).displayed.exists?

      FinancialIncentive.transaction do
        financial_incentive.save!
        financial_incentive.display! if year_published
      end
    end

    def selected_year
      requested_year = parsed_requested_year
      return requested_year if allowed_years.include?(requested_year)

      FinancialIncentive.current_year
    end

    def parsed_requested_year
      return if params[:year].blank?
      return unless params[:year].to_s.match?(/\A\d+\z/)

      params[:year].to_i
    end

    def allowed_years
      @allowed_years ||= (
        existing_years +
        [FinancialIncentive.current_year, Find::CycleTimetable.next_year]
      ).compact.uniq
    end

    def existing_years
      @existing_years ||= FinancialIncentive.distinct.order(year: :desc).pluck(:year)
    end

    def landing_years
      (existing_years + [FinancialIncentive.current_year]).compact.uniq.sort
    end

    def create_target_year
      year = Find::CycleTimetable.next_year
      year unless FinancialIncentive.for_year(year).exists?
    end

    def publish_success_flash
      {
        title: t(".success.title", year_range: FinancialIncentive.year_range(year)),
        body: [
          t(
            ".success.flag_active_html",
            feature_flag_link: helpers.govuk_link_to(
              t(".success.feature_flag_link_text"),
              support_feature_flags_path,
            ),
          ),
          t(".success.flag_inactive"),
        ],
      }
    end

    def redirect_to_year(flash)
      redirect_to year_support_financial_incentives_path(year), flash:
    end

    def update_success_flash
      subject_name = financial_incentive.subject.subject_name
      return { success: t(".success", subject_name:) } unless financial_incentive.displayed?

      {
        success: {
          title: t(".success_visible.title", subject_name:),
          body: t(".success_visible.#{financial_incentives_announced? ? :activated : :deactivated}"),
        },
      }
    end

    def financial_incentives_announced?
      FeatureFlag.active?(:bursaries_and_scholarships_announced)
    end

    def visible_update_needs_confirmation?
      financial_incentive.displayed? && !confirmed_update?
    end

    def confirmed_update?
      params[:confirmed] == "true"
    end

    def financial_incentive_params
      params.expect(
        financial_incentive: FinancialIncentive::INCENTIVE_ATTRIBUTES,
      )
    end
  end
end
