# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Previewing a course", type: :request do
  include DfESignInUserHelper

  let(:provider) { create(:provider) }
  let(:user) { create(:user, providers: [provider]) }

  before { login_user(user) }

  %i[rolled_over withdrawn].each do |status|
    it "shows copied fees when previewing a #{status} course" do
      course = create(
        :course,
        provider:,
        enrichments: [
          build(
            :course_enrichment,
            :without_content,
            status,
            course: nil,
            fee_uk_eu: 9_250,
            fee_international: nil,
            fee_schedule: "Fees are due before the course starts.",
            financial_support: "A bursary may be available.",
          ),
        ],
      )

      get preview_publish_provider_recruitment_cycle_course_path(
        provider.provider_code,
        provider.recruitment_cycle_year,
        course.course_code,
      )

      expect(response).to have_http_status(:ok)

      fees = response.parsed_body.at_css("#section-financial-support").parent
      expect(fees.text).to include("£9,250")
      expect(fees.text).to include("Fees are due before the course starts.")
      expect(fees.text).to include("A bursary may be available.")
      expect(fees.text).not_to include("Enter details about fees and financial support")
    end
  end
end
