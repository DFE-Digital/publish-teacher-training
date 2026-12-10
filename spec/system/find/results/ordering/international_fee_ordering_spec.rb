# frozen_string_literal: true

require "rails_helper"
require_relative "ordering_helper"

RSpec.describe "Search results ordering by international fee", :js, service: :find do
  include OrderingHelper
  before do
    Timecop.travel(Find::CycleTimetable.mid_cycle)
  end

  scenario "ordering courses by lowest international fee" do
    given_there_are_fee_courses_with_different_international_fees
    when_i_visit_the_find_results_page
    and_i_sort_by_lowest_international_fee
    then_the_courses_are_ordered_by_international_fee_ascending
  end

  scenario "salary courses appear after fee courses" do
    given_there_are_fee_and_salary_courses
    when_i_visit_the_find_results_page
    and_i_sort_by_lowest_international_fee
    then_salary_courses_appear_after_fee_courses
  end

  scenario "courses with NULL fees appear at the bottom" do
    given_there_are_courses_with_and_without_international_fees
    when_i_visit_the_find_results_page
    and_i_sort_by_lowest_international_fee
    then_courses_without_fees_appear_at_the_bottom
  end

  scenario "ordering courses by lowest international fee when location is present" do
    given_there_are_fee_courses_at_different_locations_with_different_international_fees
    when_i_visit_the_find_results_page_with_london_location
    and_i_sort_by_lowest_international_fee
    then_the_courses_are_ordered_by_international_fee_not_distance
  end

  def given_there_are_fee_courses_with_different_international_fees
    provider = create(:provider, provider_name: "Test Provider")

    create(:course, :published, :with_full_time_sites,
           provider:,
           name: "Expensive Course",
           course_code: "EXP1",
           fee_international: 15_000,
           enrichments: [build(:course_enrichment, :published)])

    create(:course, :published, :with_full_time_sites,
           provider:,
           name: "Cheap Course",
           course_code: "CHP1",
           fee_international: 5000,
           enrichments: [build(:course_enrichment, :published)])

    create(:course, :published, :with_full_time_sites,
           provider:,
           name: "Mid Course",
           course_code: "MID1",
           fee_international: 10_000,
           enrichments: [build(:course_enrichment, :published)])
  end

  def given_there_are_fee_and_salary_courses
    provider = create(:provider, provider_name: "Test Provider")

    create(:course, :published, :with_full_time_sites,
           provider:,
           name: "Fee Course",
           course_code: "FEE1",
           fee_international: 15_000,
           enrichments: [build(:course_enrichment, :published)])

    create(:course, :published, :with_full_time_sites, :salary,
           provider:,
           name: "Salary Course",
           course_code: "SAL1",
           fee_international: 100,
           enrichments: [build(:course_enrichment, :published)])
  end

  def given_there_are_courses_with_and_without_international_fees
    provider = create(:provider, provider_name: "Test Provider")

    create(:course, :published, :with_full_time_sites,
           provider:,
           name: "Course With Fee",
           course_code: "FEE1",
           fee_international: 10_000,
           enrichments: [build(:course_enrichment, :published)])

    create(:course, :published, :with_full_time_sites,
           provider:,
           name: "Course Without Fee",
           course_code: "NUL1",
           fee_international: nil,
           enrichments: [build(:course_enrichment, :published)])
  end

  def when_i_visit_the_find_results_page
    visit find_results_path
  end

  def and_i_sort_by_lowest_international_fee
    page.find("h3", text: "Sort by", normalize_ws: true).click
    choose "Lowest fee for non-UK citizens", visible: :hidden
    click_link_or_button "Apply filters"
  end

  def then_the_courses_are_ordered_by_international_fee_ascending
    expect(result_titles).to eq([
      "Test Provider Cheap Course (CHP1)",
      "Test Provider Mid Course (MID1)",
      "Test Provider Expensive Course (EXP1)",
    ])
  end

  def then_salary_courses_appear_after_fee_courses
    expect(result_titles).to eq([
      "Test Provider Fee Course (FEE1)",
      "Test Provider Salary Course (SAL1)",
    ])
  end

  def then_courses_without_fees_appear_at_the_bottom
    expect(result_titles).to eq([
      "Test Provider Course With Fee (FEE1)",
      "Test Provider Course Without Fee (NUL1)",
    ])
  end

  def given_there_are_fee_courses_at_different_locations_with_different_international_fees
    london = build(:location, :london)
    romford = build(:location, :romford)

    provider = create(:provider, provider_name: "Test Provider")

    create(:course, :published,
           provider:,
           name: "Expensive Course",
           course_code: "EXP1",
           fee_international: 15_000,
           enrichments: [build(:course_enrichment, :published)]).tap do |course|
             create(:course_school, course:, gias_school: create(:gias_school, latitude: london.latitude, longitude: london.longitude))
           end

    create(:course, :published,
           provider:,
           name: "Cheap Course",
           course_code: "CHP1",
           fee_international: 5000,
           enrichments: [build(:course_enrichment, :published)]).tap do |course|
             create(:course_school, course:, gias_school: create(:gias_school, latitude: romford.latitude, longitude: romford.longitude))
           end
  end

  def then_the_courses_are_ordered_by_international_fee_not_distance
    expect(result_titles).to eq([
      "Test Provider Cheap Course (CHP1)",
      "Test Provider Expensive Course (EXP1)",
    ])
  end
end
