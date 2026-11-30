# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Support course show page", travel: mid_cycle do
  include DfESignInUserHelper

  let(:provider) { create(:provider, provider_name: "2Schools Consortium", provider_code: "T92") }
  let(:accredited_provider) { create(:accredited_provider, recruitment_cycle: provider.recruitment_cycle, provider_name: "Best Practice Network") }
  let(:course) do
    create(
      :course,
      :published,
      provider:,
      name: "Primary",
      course_code: "J522",
      accredited_provider_code: accredited_provider.provider_code,
      is_send: false,
      publish_without_schools_allowed: false,
      start_date: Time.zone.local(provider.recruitment_cycle.year.to_i, 9, 1),
    )
  end

  before { host! URI(Settings.base_url).host }

  it "shows the course summary and links change actions to the support edit form" do
    login_user(create(:user, :admin))

    get support_recruitment_cycle_provider_course_path(provider.recruitment_cycle_year, provider, course)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("2Schools Consortium (T92)")
    expect(response.body).to include("Primary (J522)")
    expect(response.body).to include(course.decorate.status_text)

    edit_path = edit_support_recruitment_cycle_provider_course_path(provider.recruitment_cycle_year, provider, course)
    rows = response.parsed_body.css(".govuk-summary-list__row").index_by do |row|
      row.at_css(".govuk-summary-list__key").text.strip
    end

    expect(rows.keys).to eq([
      "Course name",
      "Course code",
      "Accredited provider",
      "Special educational needs and disability (SEND)",
      "Publishing this course without schools",
      "Start date",
    ])
    expect(rows["Course name"].at_css(".govuk-summary-list__value").text.strip).to eq("Primary")
    expect(rows["Course code"].at_css(".govuk-summary-list__value").text.strip).to eq("J522")
    expect(rows["Accredited provider"].at_css(".govuk-summary-list__value").text.strip).to eq("Best Practice Network")
    expect(rows["Special educational needs and disability (SEND)"].at_css(".govuk-summary-list__value").text.strip).to eq("No")
    expect(rows["Publishing this course without schools"].at_css(".govuk-summary-list__value").text.strip).to eq("No")
    expect(rows["Start date"].at_css(".govuk-summary-list__value").text.strip).to eq("September #{provider.recruitment_cycle.year}")
    rows.each_value do |row|
      link = row.at_css(".govuk-summary-list__actions a")
      link.css(".govuk-visually-hidden").remove
      expect(link.text.strip).to eq("Change")
      expect(link[:href]).to eq(edit_path)
    end

    publish_link = response.parsed_body.at_css("main a[href*='#description']")
    expect(publish_link.text.strip).to eq("View course in Publish")
    expect(publish_link[:href]).to eq(
      publish_provider_recruitment_cycle_course_path(
        provider.provider_code,
        course.recruitment_cycle_year,
        course.course_code,
        anchor: "description",
      ),
    )
  end
end
