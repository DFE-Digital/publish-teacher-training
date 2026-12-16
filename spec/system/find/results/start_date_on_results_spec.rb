# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Search results show the start date when a card's courses start in different months", service: :find do
  before do
    Timecop.travel(Find::CycleTimetable.mid_cycle)
    given_providers_with_biology_apprenticeships
  end

  context "with grouped results" do
    before { FeatureFlag.activate(:group_search_results) }

    scenario "searching for courses" do
      when_i_visit_the_results_page
      then_courses_that_only_differ_by_start_date_show_it
      and_courses_that_also_differ_by_something_else_show_it
      and_courses_that_start_in_the_same_month_do_not_show_it
    end
  end

  scenario "searching for courses without grouped results" do
    when_i_visit_the_results_page
    then_no_course_shows_its_start_date
  end

  def given_providers_with_biology_apprenticeships
    create_course(provider: tes_institute, course_code: "E238", start_date: Date.new(cycle_year, 1, 1))
    create_course(provider: tes_institute, course_code: "S964", start_date: Date.new(cycle_year, 9, 1))
    create_course(provider: bishop_challoner, course_code: "B001", start_date: Date.new(cycle_year, 1, 1))
    create_course(provider: bishop_challoner, course_code: "B002", start_date: Date.new(cycle_year, 9, 1), funding: :with_salary)
    create_course(provider: red_kite, course_code: "R001", start_date: Date.new(cycle_year, 9, 1))
    create_course(provider: red_kite, course_code: "R002", start_date: Date.new(cycle_year, 9, 1), funding: :with_salary)
  end

  def when_i_visit_the_results_page
    visit find_results_path
  end

  def then_courses_that_only_differ_by_start_date_show_it
    expect(course_on_card("Biology (E238)")).to have_css("p.govuk-body", exact_text: "QTS, full time, starts January #{cycle_year}")
    expect(course_on_card("Biology (S964)")).to have_css("p.govuk-body", exact_text: "QTS, full time, starts September #{cycle_year}")
  end

  def and_courses_that_also_differ_by_something_else_show_it
    expect(course_on_card("Biology (B001)")).to have_css("p.govuk-body", exact_text: "QTS, full time, starts January #{cycle_year}")
    expect(course_on_card("Biology (B002)")).to have_css("p.govuk-body", exact_text: "QTS, full time, starts September #{cycle_year}")
  end

  def and_courses_that_start_in_the_same_month_do_not_show_it
    expect(result_card("Red Kite")).to have_css(".app-search-result__course", count: 2)
    expect(result_card("Red Kite")).to have_no_content("starts")
  end

  def then_no_course_shows_its_start_date
    expect(page).to have_css(".app-search-results__item", count: 6)
    expect(page).to have_no_content("starts")
  end

  def create_course(provider:, course_code:, start_date:, funding: :with_apprenticeship)
    create(
      :course,
      :secondary,
      :published,
      :open,
      :with_full_time_sites,
      funding,
      provider:,
      course_code:,
      study_mode: "full_time",
      qualification: "qts",
      name: biology.subject_name,
      subjects: [biology],
      master_subject_id: biology.id,
    ).tap { |course| course.update_columns(start_date:) }
  end

  def result_card(text)
    page.find(".app-search-results__item", text:)
  end

  def course_on_card(course_name_and_code)
    page.find(".app-search-result__course", text: course_name_and_code)
  end

  def cycle_year
    RecruitmentCycle.current.year.to_i
  end

  def tes_institute
    @tes_institute ||= create(:provider, provider_name: "Tes Institute")
  end

  def bishop_challoner
    @bishop_challoner ||= create(:provider, provider_name: "Bishop Challoner")
  end

  def red_kite
    @red_kite ||= create(:provider, provider_name: "Red Kite Teacher Training")
  end

  def biology
    @biology ||= find_or_create(:secondary_subject, :biology)
  end
end
