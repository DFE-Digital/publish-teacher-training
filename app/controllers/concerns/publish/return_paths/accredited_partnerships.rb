# frozen_string_literal: true

module Publish
  module ReturnPaths
    module AccreditedPartnerships
    private

      def support_completion_path(_state)
        support_recruitment_cycle_provider_accredited_partnerships_path(
          provider.recruitment_cycle_year,
          provider,
        )
      end

      def publish_completion_path
        publish_provider_recruitment_cycle_accredited_partnerships_path(
          provider.provider_code,
          provider.recruitment_cycle_year,
        )
      end
    end
  end
end
