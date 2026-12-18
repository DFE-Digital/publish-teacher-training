# frozen_string_literal: true

require "rails_helper"

describe "Part-time course fee notice on Find", service: :find do
  it "links candidates to the provider through a tracked link" do
    course = create(
      :course,
      :with_part_time_sites,
      :published,
      :open,
      study_mode: :part_time,
      funding: "fee",
      fee_uk_eu: 9_000,
      enrichments: [build(:course_enrichment, :published)],
    )

    get find_course_path(course.provider_code, course.course_code)

    expect(Capybara.string(response.body)).to have_link(
      "Contact #{course.provider_name}",
      href: find_track_click_path(
        url: find_provider_path(course.provider_code, course.course_code),
        utm_content: "part_time_course_fee_contact_provider",
      ),
    )
  end
end
