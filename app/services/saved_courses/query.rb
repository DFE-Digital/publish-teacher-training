# frozen_string_literal: true

module SavedCourses
  class Query < Courses::Query
    def self.call(candidate:, params: {})
      new(candidate:, params:).call
    end

    def initialize(candidate:, params: {}) # rubocop:disable Lint/MissingSuper
      @params = params
      @applied_scopes = {}
      @scope = candidate
        .saved_courses_without_withdrawn
        .joins(course: :provider)
    end

    def call
      @scope = location_scope
      @scope = default_ordering_scope
      @scope = distance_ascending_order_scope
      @scope = newest_first_order_scope
      @scope = fee_uk_ascending_order_scope
      @scope = fee_intl_ascending_order_scope
      @scope = preload_scope
      @scope
    end

  private

    def location_scope
      return @scope if params[:latitude].blank? || params[:longitude].blank?

      latitude = Float(params[:latitude])
      longitude = Float(params[:longitude])

      @applied_scopes[:location] = { latitude:, longitude:, radius: radius_in_miles }

      schools_location_scope(latitude:, longitude:)
    end

    # Distance annotation over course_school -> gias_school. Saved courses are
    # annotated with distance but not filtered by radius. Previous-cycle courses
    # are retained when they have no school with coordinates.
    def schools_location_scope(latitude:, longitude:)
      @scope
        .joins(<<~SQL)
          LEFT JOIN course_school ON course_school.course_id = course.id
          LEFT JOIN gias_school ON (
            gias_school.id = course_school.gias_school_id
            AND gias_school.latitude IS NOT NULL
            AND gias_school.longitude IS NOT NULL
          )
        SQL
        .where("gias_school.id IS NOT NULL OR provider.recruitment_cycle_id <> ?", current_recruitment_cycle_id)
        .select(
          Course.sanitize_sql_array(
            [
              <<~SQL.squish,
                saved_course.*,
                MIN(ST_DistanceSphere(
                  ST_SetSRID(ST_MakePoint(gias_school.longitude::float, gias_school.latitude::float), 4326),
                  ST_SetSRID(ST_MakePoint(?::float, ?::float), 4326)
                ) / ?) AS minimum_distance_to_search_location
              SQL
              longitude,
              latitude,
              Geolocation::METRES_PER_MILE,
            ],
          ),
        )
        .group("saved_course.id, provider.provider_name")
    end

    def default_order_name
      @applied_scopes[:location].present? ? "distance" : "newest_first"
    end

    # Override: fall back to newest_first when distance is requested
    # but no location was provided (the column doesn't exist without location_scope).
    def distance_ascending_order_scope
      return @scope unless params[:order] == "distance"

      if @applied_scopes[:location].blank?
        params[:order] = "newest_first"
        return @scope
      end

      @applied_scopes[:order] = params[:order]

      @scope.order("minimum_distance_to_search_location ASC, LOWER(provider.provider_name) ASC, saved_course.id ASC")
    end

    def newest_first_order_scope
      return @scope unless params[:order] == "newest_first"

      @applied_scopes[:order] = params[:order]

      @scope.order("saved_course.created_at DESC, saved_course.id DESC")
    end

    # Override: select saved_course.* instead of course.* and adjust GROUP BY
    # so SavedCourse attributes (like course_id) are available on the result.
    #
    # Previous-cycle courses are kept whether or not they were published.
    # Current-cycle courses still need a published enrichment.
    def fee_uk_ascending_order_scope
      return @scope unless params[:order] == "fee_uk_ascending"

      @applied_scopes[:order] = params[:order]

      @scope
        .select("saved_course.*, #{funding_sorting}, provider.provider_name, course.fee_uk_eu as uk_fee")
        .where(published_or_previous_cycle_sql)
        .group("saved_course.id, course.id, provider.id, provider.provider_name")
        .order(
          {
            "fee_funding" => :asc,
            "uk_fee" => :asc,
            courses_table[:name] => :asc,
            providers_table[:provider_name] => :asc,
            courses_table[:course_code] => :asc,
            courses_table[:id] => :asc,
          },
        )
    end

    def fee_intl_ascending_order_scope
      return @scope unless params[:order] == "fee_intl_ascending"

      @applied_scopes[:order] = params[:order]

      @scope
        .select("saved_course.*, #{funding_sorting}, provider.provider_name, course.fee_international as intl_fee")
        .where(published_or_previous_cycle_sql)
        .group("saved_course.id, course.id, provider.id, provider.provider_name")
        .order(
          {
            "fee_funding" => :asc,
            "intl_fee" => :asc,
            courses_table[:name] => :asc,
            providers_table[:provider_name] => :asc,
            courses_table[:course_code] => :asc,
            courses_table[:id] => :asc,
          },
        )
    end

    def preload_scope
      @scope.preload(
        course: [
          :latest_published_enrichment,
          { provider: :recruitment_cycle },
          { subjects: [:financial_incentive] },
        ],
      )
    end

    def published_or_previous_cycle_sql
      Course.sanitize_sql_array(
        [
          <<~SQL.squish,
            EXISTS (
              SELECT 1 FROM course_enrichment
              WHERE course_enrichment.course_id = course.id
                AND course_enrichment.status = ?
            )
            OR provider.recruitment_cycle_id <> ?
          SQL
          CourseEnrichment.statuses[:published],
          current_recruitment_cycle_id,
        ],
      )
    end

    def current_recruitment_cycle_id
      @current_recruitment_cycle_id ||= RecruitmentCycle.current_recruitment_cycle!.id
    end
  end
end
