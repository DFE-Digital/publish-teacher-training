# frozen_string_literal: true

module Publish
  module Schools
    class SearchService
      include ServicePattern

      DEFAULT_LIMIT = 15

      Result = Struct.new(:schools, :limit, keyword_init: true)

      def initialize(query: nil, limit: DEFAULT_LIMIT)
        @query = StripPunctuationService.call(string: query)
        @town_prefix = query.strip.tr("’", "'") if query&.match?(/\w['’]\w/)
        @limit = limit
      end

      def call
        Result.new(schools: specified_schools, limit:)
      end

    private

      attr_reader :query, :town_prefix, :limit

      def specified_schools
        schools = GiasSchool.available
        schools = matching_schools(schools) if query
        schools = schools.limit(limit) if limit
        schools.reorder(:name)
      end

      def matching_schools(schools)
        return schools.search(query) unless town_prefix

        # Only school names have punctuation-free tokens in the index. Search
        # up to the apostrophe, then check the full prefix against the town.
        before_apostrophe = StripPunctuationService.call(string: town_prefix.partition("'").first)
        prefix = "#{GiasSchool.sanitize_sql_like(town_prefix)}%"
        towns = matching_ids(before_apostrophe).where("REPLACE(town, ?, ?) ILIKE ?", "’", "'", prefix)
        schools.where("gias_school.id IN (? UNION ALL ?)", matching_ids(query), towns)
      end

      def matching_ids(words)
        GiasSchool.search(words).reorder(nil).select(:id)
      end
    end
  end
end
