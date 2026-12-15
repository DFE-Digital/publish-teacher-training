# frozen_string_literal: true

require "rails_helper"

RSpec.describe Courses::ResultCardComponent, type: :component do
  let(:provider) { create(:provider, provider_name: "Bishop Challoner") }
  let(:mathematics) { find_or_create(:secondary_subject, :mathematics) }

  let(:fee_course) do
    create(
      :course,
      :secondary,
      :closed,
      provider:,
      name: "Mathematics",
      course_code: "M001",
      funding: "fee",
      qualification: "pgce_with_qts",
      study_mode: "full_time",
      subjects: [mathematics],
      fee_uk_eu: 9_535,
      enrichments: [build(:course_enrichment, :published)],
    )
  end
  let(:salaried_course) do
    create(
      :course,
      :secondary,
      :open,
      :with_salary,
      provider:,
      name: "Mathematics",
      course_code: "M002",
      qualification: "qts",
      study_mode: "part_time",
      subjects: [mathematics],
    )
  end
  let(:courses) { [fee_course, salaried_course] }
  let(:options) { {} }

  let(:result_card) { render_inline(described_class.new(courses:, **options)) }

  def course_details(course_code)
    result_card.css(".app-search-result__course").find { |details| details.text.include?(course_code) }
  end

  def squish_html(html)
    html.to_s.gsub(/>\s+</, "><").squish
  end

  context "with one course" do
    let(:courses) { [fee_course] }

    it "looks the same as today's card" do
      today = render_inline(Courses::SummaryCardComponent.new(course: fee_course))

      expect(squish_html(result_card)).to eq(squish_html(today))
    end
  end

  context "with several courses from one provider" do
    it "shows the provider once, as the card's heading" do
      expect(result_card).to have_css("li.app-search-results__item", count: 1)
      expect(result_card).to have_css("h2", count: 1)
      expect(result_card).to have_css("h2.govuk-summary-card__title", text: "Bishop Challoner")
    end

    it "lists each course under it, in the order given" do
      links = result_card.css(".govuk-summary-card__content h3 a.app-search-result__course-name")

      expect(links.map(&:text)).to eq(["Mathematics (M001) at Bishop Challoner", "Mathematics (M002) at Bishop Challoner"])
    end

    # The stylesheet draws the divider between courses, so no rule is needed.
    it "wraps each course so the stylesheet can divide them" do
      expect(result_card).to have_css(".govuk-summary-card__content > .app-search-result__course", count: 2)
      expect(result_card).to have_no_css("hr")
    end

    it "shows each course's own status, funding, qualification and study mode" do
      expect(course_details("M001")).to have_text("Not accepting applications")
      expect(course_details("M001")).to have_text("£9,535 fee for UK citizens")
      expect(course_details("M001")).to have_text("QTS with PGCE, full time")

      expect(course_details("M002")).not_to have_text("Not accepting applications")
      expect(course_details("M002")).to have_text("Salary")
      expect(course_details("M002")).to have_text("QTS, part time")
    end

    it "shows the school experience box only on the course that has it" do
      allow(salaried_course).to receive(:show_school_experience?).and_return(true)

      expect(course_details("M001")).not_to have_css(".app-search-result__school-experience")
      expect(course_details("M002")).to have_css(".app-search-result__school-experience")
    end

    context "when searching by location" do
      let(:options) { { location: "Birmingham" } }

      before do
        fee_course.define_singleton_method(:minimum_distance_to_search_location) { 1.2 }
        salaried_course.define_singleton_method(:minimum_distance_to_search_location) { 4.6 }
      end

      it "shows each course's own distance" do
        expect(course_details("M001")).to have_text("2 miles")
        expect(course_details("M002")).to have_text("5 miles")
      end
    end
  end

  context "when the provider's courses share an accredited provider" do
    let(:accredited_provider) { create(:provider, :accredited_provider, provider_name: "Newman University") }
    let(:options) { { accredited_provider_names: { accredited_provider.provider_code => "Newman University" } } }

    before { courses.each { |course| course.update!(accredited_provider_code: accredited_provider.provider_code) } }

    it "shows it once, in the heading" do
      expect(result_card).to have_css(".govuk-summary-card__title", text: "Accredited by Newman University")
      expect(result_card).to have_text("Accredited by Newman University", count: 1)
    end

    context "when the provider has the subject with more than one accredited provider" do
      let(:options) do
        {
          accredited_provider_names: { accredited_provider.provider_code => "Newman University" },
          accredited_provider_conflicts: Set[[provider.id, fee_course.master_subject_id]],
        }
      end

      it "shows it under each course instead" do
        expect(result_card).not_to have_css(".govuk-summary-card__title", text: "Accredited by")
        expect(course_details("M001")).to have_text("accredited by Newman University")
        expect(course_details("M002")).to have_text("accredited by Newman University")
      end
    end
  end

  # The search's accredited provider conflicts leave out self-accredited
  # courses, so a group can mix the two without being one of them.
  context "when only some of the provider's courses have an accredited provider" do
    let(:accredited_provider) { create(:provider, :accredited_provider, provider_name: "Newman University") }
    let(:options) { { accredited_provider_names: { accredited_provider.provider_code => "Newman University" } } }

    let(:courses) { [salaried_course, fee_course] }

    before { salaried_course.update!(accredited_provider_code: accredited_provider.provider_code) }

    it "shows the accredited provider only under its course" do
      expect(result_card).not_to have_css(".govuk-summary-card__title", text: "Accredited by")
      expect(course_details("M001")).not_to have_text("accredited by")
      expect(course_details("M002")).to have_text("accredited by Newman University")
    end

    context "when not searching by provider" do
      let(:options) { { accredited_provider_names: { accredited_provider.provider_code => "Newman University" }, provider_search: false } }

      it "still shows the accredited provider under its course" do
        expect(course_details("M001")).not_to have_text("accredited by")
        expect(course_details("M002")).to have_text("accredited by Newman University")
      end
    end
  end

  context "when not searching by provider" do
    let(:newman) { create(:provider, :accredited_provider, provider_name: "Newman University") }
    let(:birmingham) { create(:provider, :accredited_provider, provider_name: "Birmingham City University") }
    let(:names) { { newman.provider_code => "Newman University", birmingham.provider_code => "Birmingham City University" } }
    let(:options) { { accredited_provider_names: names, provider_search: false } }

    context "when the courses share an accredited provider" do
      before { courses.each { |course| course.update!(accredited_provider_code: newman.provider_code) } }

      it "doesn't show it" do
        expect(result_card).not_to have_text(/accredited by/i)
      end
    end

    context "with one course" do
      let(:courses) { [fee_course] }

      before { fee_course.update!(accredited_provider_code: newman.provider_code) }

      it "doesn't show its accredited provider" do
        expect(result_card).not_to have_text(/accredited by/i)
      end
    end

    context "when the courses have different accredited providers" do
      before do
        fee_course.update!(accredited_provider_code: newman.provider_code)
        salaried_course.update!(accredited_provider_code: birmingham.provider_code)
      end

      it "shows each course's under its name" do
        expect(result_card).not_to have_css(".govuk-summary-card__title", text: "Accredited by")
        expect(course_details("M001")).to have_text("accredited by Newman University")
        expect(course_details("M002")).to have_text("accredited by Birmingham City University")
      end
    end
  end

  describe "the age range" do
    def age_range_text(course_code)
      course_details(course_code)&.at_css("p.govuk-hint")&.text&.squish
    end

    context "with grouped results" do
      before { FeatureFlag.activate(:group_search_results) }

      context "when a secondary course is on its own card" do
        let(:courses) { [fee_course] }

        it "is hidden" do
          expect(result_card).to have_no_text("Ages")
        end
      end

      context "when every secondary course on the card has the same age range" do
        before { courses.each { |course| course.update!(age_range_in_years: "11_to_16") } }

        it "is hidden on every course" do
          expect(result_card).to have_no_text("Ages")
        end
      end

      context "when the secondary courses on the card have different age ranges" do
        before do
          fee_course.update!(age_range_in_years: "11_to_16")
          salaried_course.update!(age_range_in_years: "11_to_18")
        end

        it "shows each course's own age range" do
          expect(age_range_text("M001")).to eq("Ages 11 to 16")
          expect(age_range_text("M002")).to eq("Ages 11 to 18")
        end
      end

      # Once any course's age range differs, every course on the card shows its
      # own, not only the one that's different.
      context "when only one course on the card has a different age range" do
        let(:courses) do
          [fee_course, salaried_course] + %w[M003 M004 M005].map do |course_code|
            create(:course, :secondary, provider:, name: "Mathematics", course_code:, subjects: [mathematics])
          end
        end

        before { fee_course.update!(age_range_in_years: "14_to_19") }

        it "shows the age range on every course" do
          expect(age_range_text("M001")).to eq("Ages 14 to 19")
          %w[M002 M003 M004 M005].each { |course_code| expect(age_range_text(course_code)).to eq("Ages 11 to 18") }
        end
      end

      context "with primary courses" do
        let(:primary) { find_or_create(:primary_subject, :primary) }
        let(:courses) do
          %w[P001 P002].map do |course_code|
            create(:course, :primary, provider:, name: "Primary", course_code:, age_range_in_years: "5_to_11", subjects: [primary])
          end
        end

        it "shows it on every course, even when they share it" do
          expect(age_range_text("P001")).to eq("Ages 5 to 11")
          expect(age_range_text("P002")).to eq("Ages 5 to 11")
        end

        context "when a primary course is on its own card" do
          let(:courses) { [create(:course, :primary, provider:, age_range_in_years: "5_to_11", subjects: [primary])] }

          it "shows it" do
            expect(result_card).to have_text("Ages 5 to 11")
          end
        end
      end

      context "when a further education course is on its own card" do
        let(:courses) { [create(:course, :further_education, provider:, age_range_in_years: "14_to_19")] }

        it "shows it" do
          expect(result_card).to have_text("Ages 14 to 19")
        end
      end
    end

    context "without grouped results" do
      let(:courses) { [fee_course] }

      before { fee_course.update!(age_range_in_years: "11_to_16") }

      it "shows it on a secondary course, as today" do
        expect(result_card).to have_text("Ages 11 to 16")
      end
    end
  end

  # Courses that are the same in everything the card shows can only be told
  # apart by their start date, so it follows their study mode.
  describe "the start date" do
    def apprenticeship(course_code, start_date, **attributes)
      create(
        :course,
        :secondary,
        :open,
        :with_apprenticeship,
        provider:,
        name: "Mathematics",
        course_code:,
        qualification: "qts",
        study_mode: "full_time",
        subjects: [mathematics],
        **attributes,
      ).tap { |course| course.update_columns(start_date:) }
    end

    # Both fees are always set, as the enrichment factory randomises them.
    def fee_course(course_code, start_date, fee_uk_eu: 9_535, fee_international: 17_000)
      apprenticeship(
        course_code,
        start_date,
        funding: "fee",
        program_type: :higher_education_programme,
        enrichments: [build(:course_enrichment, :published, fee_uk_eu:, fee_international:)],
      )
    end

    def study_mode_line(course_code)
      course_details(course_code).css("p.govuk-body").map { |line| line.text.squish }.find { |text| text.start_with?("QTS") }
    end

    let(:january_course) { apprenticeship("M001", Date.new(2027, 1, 1)) }
    let(:september_course) { apprenticeship("M002", Date.new(2027, 9, 1)) }
    let(:courses) { [january_course, september_course] }

    context "with grouped results" do
      before { FeatureFlag.activate(:group_search_results) }

      context "when the courses are the same apart from their start date" do
        it "shows each course's own start month after its study mode" do
          expect(study_mode_line("M001")).to eq("QTS, full time, starts January 2027")
          expect(study_mode_line("M002")).to eq("QTS, full time, starts September 2027")
        end
      end

      context "when fee-paying courses with a bursary are the same apart from their start date" do
        let(:january_course) { fee_course("M001", Date.new(2027, 1, 1)) }
        let(:september_course) { fee_course("M002", Date.new(2027, 9, 1)) }

        before do
          FeatureFlag.activate(:bursaries_and_scholarships_announced)
          mathematics.financial_incentive.update!(bursary_amount: "20000")
        end

        it "shows each course's own start month" do
          expect(course_details("M001")).to have_text("£9,535 fee for UK citizens - Bursaries available")
          expect(course_details("M001")).to have_text("£17,000 fee for non-UK citizens")
          expect(study_mode_line("M001")).to eq("QTS, full time, starts January 2027")
          expect(study_mode_line("M002")).to eq("QTS, full time, starts September 2027")
        end
      end

      # Salaried and apprenticeship courses don't show a fee, so one left over
      # from their enrichment doesn't tell them apart.
      context "when the courses only differ by a fee their funding doesn't show" do
        let(:january_course) { apprenticeship("M001", Date.new(2027, 1, 1), enrichments: [build(:course_enrichment, :published, fee_uk_eu: 9_535, fee_international: 17_000)]) }
        let(:september_course) { apprenticeship("M002", Date.new(2027, 9, 1), enrichments: [build(:course_enrichment, :published, fee_uk_eu: 9_250, fee_international: 15_000)]) }

        it "shows each course's own start month" do
          expect(study_mode_line("M001")).to eq("QTS, full time, starts January 2027")
          expect(study_mode_line("M002")).to eq("QTS, full time, starts September 2027")
        end
      end

      # Without employing schools the card says so instead of the distance.
      context "when the courses only differ by a distance the card doesn't show" do
        let(:options) { { location: "Manchester" } }
        let(:january_course) { apprenticeship("M001", Date.new(2027, 1, 1), publish_without_schools_allowed: true) }
        let(:september_course) { apprenticeship("M002", Date.new(2027, 9, 1), publish_without_schools_allowed: true) }

        before do
          january_course.define_singleton_method(:minimum_distance_to_search_location) { 0.4 }
          september_course.define_singleton_method(:minimum_distance_to_search_location) { 2.6 }
        end

        it "shows each course's own start month" do
          expect(result_card).to have_text("No employing schools listed", count: 2)
          expect(study_mode_line("M001")).to eq("QTS, full time, starts January 2027")
          expect(study_mode_line("M002")).to eq("QTS, full time, starts September 2027")
        end
      end

      context "when the courses also start in the same month" do
        let(:september_course) { apprenticeship("M002", Date.new(2027, 1, 15)) }

        it "doesn't show it, as the month wouldn't tell them apart" do
          expect(result_card).to have_no_text("starts")
        end
      end

      context "when something else the card shows tells the courses apart" do
        {
          "funding" => { funding: "salary", program_type: :school_direct_salaried_training_programme },
          "study mode" => { study_mode: "part_time" },
          "qualification" => { qualification: "pgce_with_qts" },
          "age range" => { age_range_in_years: "11_to_16" },
          "application status" => { application_status: :closed },
        }.each do |difference, attributes|
          context "when it's the #{difference}" do
            let(:september_course) { apprenticeship("M002", Date.new(2027, 9, 1), **attributes) }

            it "doesn't show it" do
              expect(result_card).to have_no_text("starts")
            end
          end
        end

        context "when it's the UK fee" do
          let(:january_course) { fee_course("M001", Date.new(2027, 1, 1), fee_uk_eu: 9_535) }
          let(:september_course) { fee_course("M002", Date.new(2027, 9, 1), fee_uk_eu: 9_250) }

          it "doesn't show it" do
            expect(result_card).to have_no_text("starts")
          end
        end

        context "when it's the international fee" do
          let(:january_course) { fee_course("M001", Date.new(2027, 1, 1), fee_international: 17_000) }
          let(:september_course) { fee_course("M002", Date.new(2027, 9, 1), fee_international: 15_000) }

          it "doesn't show it" do
            expect(result_card).to have_no_text("starts")
          end
        end

        context "when it's the distance to the nearest school" do
          let(:options) { { location: "Manchester" } }

          before do
            january_course.define_singleton_method(:minimum_distance_to_search_location) { 0.4 }
            september_course.define_singleton_method(:minimum_distance_to_search_location) { 2.6 }
          end

          it "doesn't show it" do
            expect(result_card).to have_no_text("starts")
          end
        end
      end

      # Once any course's start month differs, every course that looks the same
      # shows its own, not only the one that's different.
      context "when only one of several identical courses starts in a different month" do
        let(:courses) do
          [january_course] + %w[M002 M003 M004 M005 M006].map { |course_code| apprenticeship(course_code, Date.new(2027, 9, 1)) }
        end

        it "shows the start month on every course" do
          expect(study_mode_line("M001")).to eq("QTS, full time, starts January 2027")
          %w[M002 M003 M004 M005 M006].each { |course_code| expect(study_mode_line(course_code)).to eq("QTS, full time, starts September 2027") }
        end
      end

      context "when only some of the card's courses differ by start date alone" do
        let(:salaried) { apprenticeship("M003", Date.new(2027, 9, 1), funding: "salary", program_type: :school_direct_salaried_training_programme) }
        let(:courses) { [january_course, september_course, salaried] }

        it "shows it only on those courses" do
          expect(study_mode_line("M001")).to eq("QTS, full time, starts January 2027")
          expect(study_mode_line("M002")).to eq("QTS, full time, starts September 2027")
          expect(study_mode_line("M003")).to eq("QTS, full time")
        end
      end

      context "when a course is on its own card" do
        let(:courses) { [january_course] }

        it "doesn't show it" do
          expect(result_card).to have_no_text("starts")
        end
      end

      # The rule compares what the page has already loaded, so it adds no
      # queries to the results page. Fee courses with a bursary read the
      # enrichment and financial incentive, which salaried and apprenticeship
      # courses skip, so the card has both. The courses are preloaded as the
      # search preloads them, and rendered under the query cache, as a request
      # is. (Fee courses already look up the secondary subjects for their
      # bursary, which only the query cache keeps to one query.) Feature flag
      # lookups aren't counted.
      context "with the courses preloaded as the search preloads them" do
        let(:courses) do
          [
            fee_course("M001", Date.new(2027, 1, 1)),
            fee_course("M002", Date.new(2027, 9, 1)),
            apprenticeship("M003", Date.new(2027, 1, 1)),
            apprenticeship("M004", Date.new(2027, 9, 1)),
          ]
        end
        let!(:preloaded) do
          Course.where(id: courses.map(&:id)).order(:course_code).preload(
            :schools, :latest_published_enrichment, provider: :recruitment_cycle, subjects: [:financial_incentive]
          ).to_a
        end

        before do
          FeatureFlag.activate(:bursaries_and_scholarships_announced)
          mathematics.financial_incentive.update!(bursary_amount: "20000")
        end

        it "makes no more queries than ungrouped results" do
          card = nil
          grouped_queries = count_queries { card = render_inline(described_class.new(courses: preloaded)) }
          FeatureFlag.deactivate(:group_search_results)
          ungrouped_queries = count_queries { render_inline(described_class.new(courses: preloaded)) }

          expect(card).to have_text("£9,535 fee for UK citizens - Bursaries available", count: 2)
          expect(card).to have_text("starts January 2027", count: 2)
          expect(card).to have_text("starts September 2027", count: 2)
          expect(grouped_queries).to eq(ungrouped_queries)
        end
      end

      def count_queries(&)
        queries = 0
        counter = lambda do |*, payload|
          next if payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:cached] || payload[:sql].include?("feature_flag_state")

          queries += 1
        end
        ActiveRecord::Base.cache { ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &) }
        queries
      end
    end

    context "without grouped results" do
      it "doesn't show it" do
        expect(result_card).to have_no_text("starts")
      end
    end
  end
end
