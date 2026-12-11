# frozen_string_literal: true

require "rails_helper"

RSpec.describe SavedCourses::SummaryCardComponent, type: :component do
  include Rails.application.routes.url_helpers

  subject(:summary_card_content) do
    rendered.text.squish
  end

  let(:rendered) { render_inline(described_class.new(saved_course:, current_cycle_course:)) }
  let(:current_cycle_course) { nil }

  let(:saved_course) do
    create(
      :saved_course,
      candidate:,
      course:,
    )
  end

  let(:candidate) { create(:candidate) }

  let(:subject_with_incentives) do
    create(:secondary_subject, :physics, bursary_amount: 20_000, scholarship: 22_000)
  end

  let(:course) do
    create(
      :course,
      :secondary,
      :open,
      name: "Physics",
      course_code: "S252",
      provider: build(:provider, provider_name: "Best Practice Network", provider_code: "RO1"),
      subjects: [subject_with_incentives],
      master_subject_id: subject_with_incentives.id,
      fee_uk_eu: 9535,
      fee_international: 17_500,
      enrichments: [create(:course_enrichment, :published)],
    )
  end

  before do
    FeatureFlag.activate(:bursaries_and_scholarships_announced)
  end

  it "renders a link to the course in Find" do
    expect(rendered).to have_link(
      "Best Practice Network",
      href: find_course_path(provider_code: "RO1", course_code: "S252"),
    )
  end

  context "when the course is from a previous recruitment cycle" do
    before do
      course.provider.update!(
        recruitment_cycle: find_or_create(:recruitment_cycle, :previous),
      )
    end

    it "renders the course title without a link" do
      expect(rendered).to have_text("Best Practice Network")
      expect(rendered).to have_text("Physics (S252)")
      expect(rendered).not_to have_link(
        "Best Practice Network",
        href: find_course_path(provider_code: "RO1", course_code: "S252"),
      )
    end

    it "renders a previous-year tag" do
      expect(rendered).to have_css(".govuk-tag", text: "Course from a previous year")
    end

    context "when the same published course exists in the current cycle" do
      let(:current_cycle_course) do
        create(
          :course,
          :published,
          course_code: course.course_code,
          provider: create(
            :provider,
            provider_code: course.provider_code,
            recruitment_cycle: find_or_create(:recruitment_cycle),
          ),
        )
      end

      it "links to the current-cycle course" do
        expect(rendered).to have_link(
          "View this year's course",
          href: find_course_path(
            provider_code: current_cycle_course.provider_code,
            course_code: current_cycle_course.course_code,
          ),
        )
      end
    end

    context "when the same course does not exist in the current cycle" do
      it "does not render a current-cycle course link" do
        expect(rendered).not_to have_link("View this year's course")
      end
    end
  end

  it "renders a delete button that submits to the destroy route" do
    expect(rendered).to have_button("Delete")
    expect(rendered).to have_css("form[action='#{find_candidate_saved_course_path(saved_course)}']")
  end

  it "renders fee and bursary content" do
    expect(summary_card_content).to include("Fee or salary")
    expect(summary_card_content).to include("£9,535 fee for UK citizens")
    expect(summary_card_content).to include("£17,500 fee for Non-UK citizens")
    expect(summary_card_content).to include("Scholarships of £22,000 or bursaries of £20,000 are available")
  end

  it "renders a note row with an add-note link" do
    expect(summary_card_content).to include("Note")
    expect(rendered).to have_link("Add a note", href: edit_find_candidate_saved_course_note_path(saved_course))
  end

  it "does not render note actions when there is no note" do
    expect(rendered).not_to have_link("Edit")
    expect(rendered).not_to have_css("form[action='#{find_candidate_saved_course_note_path(saved_course)}']")
  end

  context "when a note has been added" do
    let(:saved_course) do
      create(
        :saved_course,
        candidate:,
        course:,
        note: "My note text",
      )
    end

    it "renders the note and edit/delete actions" do
      expect(summary_card_content).to include("Note")
      expect(summary_card_content).to include("My note text")
      expect(rendered).to have_link("Edit", href: edit_find_candidate_saved_course_note_path(saved_course))
      expect(rendered).to have_button("Delete")
      expect(rendered).to have_css("form[action='#{find_candidate_saved_course_note_path(saved_course)}']")
    end

    it "renders the note value with 19px styling" do
      expect(rendered).to have_css("[class~='govuk-!-font-size-19']", text: "My note text")
    end

    it "renders note with simple_format, preserving new lines" do
      saved_course.update!(note: "Line one\nLine two\n\nLine three")

      rendered_component = render_inline(described_class.new(saved_course:))
      note_value = rendered_component.at_css("[class~='govuk-!-font-size-19']")
      note_text = note_value&.text

      expect(note_value).to be_present
      expect(note_text).to eq("Line one\nLine two\n\nLine three")
    end

    it "renders delete note as a real DELETE form (not a link)" do
      form = rendered.css("form[action='#{find_candidate_saved_course_note_path(saved_course)}']").first
      expect(form).to be_present
      expect(form.css("input[name='_method'][value='delete']")).to be_present
    end
  end

  context "when the course is published without an employing school" do
    let(:course) { create(:course, funding:, publish_without_schools_allowed: true) }

    context "when funding is 'salary'" do
      let(:funding) { :salary }

      it "shows 'No employing schools listed' as the value" do
        expect(summary_card_content).to include("No employing schools listed")
      end

      it "does not show the misleading placement-school hint" do
        expect(summary_card_content).not_to include("Add a location to see the nearest potential placement school")
      end
    end

    context "when funding is 'apprenticeship'" do
      let(:funding) { :apprenticeship }

      it "shows 'No employing schools listed' as the value" do
        expect(summary_card_content).to include("No employing schools listed")
      end
    end

    context "when funding is 'fee'" do
      let(:funding) { :fee }

      it "shows 'No employing schools listed' as the value" do
        expect(summary_card_content).to include("No employing schools listed")
      end
    end

    context "when the salaried course has a school attached" do
      let(:funding) { :salary }

      before { create(:course_school, course:) }

      it "does not show 'No employing schools listed'" do
        expect(summary_card_content).not_to include("No employing schools listed")
      end
    end
  end

  context "when searching by location" do
    let(:rendered) do
      render_inline(described_class.new(saved_course:, location: "Cornwall, UK", short_address: "Cornwall", centre_of_location:))
    end

    before { saved_course.define_singleton_method(:minimum_distance_to_search_location) { 3.2 } }

    context "when searching by city or region" do
      let(:centre_of_location) { true }

      it "says the distance is from the centre of the location" do
        expect(summary_card_content).to include("Nearest placement school 4 miles from the centre of Cornwall")
      end
    end

    context "when searching by postcode or address" do
      let(:centre_of_location) { false }

      it "says the distance is from the location" do
        expect(summary_card_content).to include("Nearest placement school 4 miles from Cornwall")
      end
    end
  end
end
