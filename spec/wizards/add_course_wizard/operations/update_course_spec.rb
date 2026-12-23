# frozen_string_literal: true

require "rails_helper"

RSpec.describe CourseWizard::Operations::UpdateCourse, type: :wizard do
  include_context "edit_course_wizard"

  let(:deadline) { (provider.recruitment_cycle.application_end_date - 1.day).end_of_day }

  # Answers given in an edit, then the operation run as the edit controller
  # runs it on the edit's last request
  def update(entry, answers, step: entry)
    start_edit_of(entry)
    wizard = edit_request(step)
    wizard.state_store.write(answers)
    wizard.execute_operation(operation_class: described_class, step: wizard.current_step)
  end

  context "when a fee-paying course becomes salaried" do
    let(:course) { create(:course, :fee_type_based, provider:, can_sponsor_student_visa: true, can_sponsor_skilled_worker_visa: false) }

    it "saves the funding and the skilled worker visa, and stops sponsoring student visas" do
      result = update(:funding_type, { funding_type: "salary", can_sponsor_skilled_worker_visa: true, visa_sponsorship_application_deadline_required: false })

      expect(result).to eq(success: true, changed: true)
      course.reload
      expect(course.funding).to eq("salary")
      expect(course.can_sponsor_skilled_worker_visa).to be(true)
      expect(course.can_sponsor_student_visa).to be(false)
      expect(course.program_type).to eq(Courses::AssignProgramTypeService.new.execute("salary", course.dup).to_s)
    end

    it "clears the fee fields of the draft enrichment" do
      enrichment = create(:course_enrichment, :initial_draft, course:, fee_uk_eu: 9_000, financial_support: "Bursaries")
      course.reload

      update(:funding_type, { funding_type: "salary", can_sponsor_skilled_worker_visa: false })

      expect(enrichment.reload).to have_attributes(fee_uk_eu: nil, financial_support: nil)
    end

    it "clears the course's fees" do
      course.update!(fee_uk_eu: 9_000, fee_international: 14_000, financial_support: "Bursaries")

      update(:funding_type, { funding_type: "salary", can_sponsor_skilled_worker_visa: false })

      expect(course.reload).to have_attributes(fee_uk_eu: nil, fee_international: nil, financial_support: nil)
    end
  end

  # No funding or visa change brings a question outside the edit onto the
  # path today. The edit refuses to save if one ever does, rather than save
  # a course with that question unanswered.
  context "when the change brought in a question the edit does not ask" do
    let(:course) { create(:course, :fee_type_based, provider:, can_sponsor_student_visa: false) }

    def update_with_start_date(start_date, added:)
      start_edit_of(:funding_type)
      wizard = edit_request(:funding_type)
      wizard.state_store.write(funding_type: "salary", can_sponsor_skilled_worker_visa: false, start_date:)
      wizard.set_metadata(:review_added, added)
      wizard.execute_operation(operation_class: described_class, step: wizard.current_step)
    end

    it "does not save the course while that question has no valid answer" do
      result = update_with_start_date(nil, added: %w[start_date])

      expect(result).to eq(success: false, errors: [I18n.t("publish.courses.edit_wizards.update.unasked_steps")])
      expect(course.reload.funding).to eq("fee")
    end

    it "saves the course once that question has a valid answer" do
      start_date = Courses::CycleStartMonths.labels_for(provider.recruitment_cycle_year.to_i).first

      expect(update_with_start_date(start_date, added: %w[start_date])).to eq(success: true, changed: true)
    end

    it "saves the course when the answer that is not valid was there before the change" do
      expect(update_with_start_date(nil, added: [])).to eq(success: true, changed: true)
    end
  end

  context "when a course starts asking for a visa sponsorship deadline" do
    let(:course) { create(:course, :fee_type_based, provider:, can_sponsor_student_visa: false) }

    it "saves the deadline at the end of the day" do
      result = update(
        :visa,
        {
          can_sponsor_student_visa: true,
          visa_sponsorship_application_deadline_required: true,
          visa_sponsorship_application_deadline_at: CourseWizard::Draft::DateParts.parse(deadline),
        },
        step: :visa_sponsorship_application_deadline_at,
      )

      expect(result).to eq(success: true, changed: true)
      expect(course.reload.visa_sponsorship_application_deadline_at).to be_within(1.second).of(deadline.to_date.in_time_zone.end_of_day)
    end
  end

  context "with a course that sponsors visas with a deadline" do
    let(:course) { create(:course, :fee_type_based, provider:, can_sponsor_student_visa: true, visa_sponsorship_application_deadline_at: deadline) }

    it "clears the deadline when it is no longer required" do
      update(:visa_sponsorship_application_deadline_required, { visa_sponsorship_application_deadline_required: false })

      expect(course.reload.visa_sponsorship_application_deadline_at).to be_nil
      expect(course.can_sponsor_student_visa).to be(true)
    end

    it "clears the deadline when the course stops sponsoring visas" do
      update(:visa, { can_sponsor_student_visa: false }, step: :visa_sponsorship)

      expect(course.reload.visa_sponsorship_application_deadline_at).to be_nil
    end

    it "saves nothing when the answers do not change the course" do
      result = update(:visa, {}, step: :visa_sponsorship)

      expect(result).to eq(success: true, changed: false)
      expect(course.reload.updated_at).to eq(course.updated_at)
    end
  end

  context "when the course rejects the change" do
    let(:course) do
      create(:course, :salary_type_based, provider:, can_sponsor_skilled_worker_visa: false,
                                          school_experience_required: true, school_experience_required_content: "Two weeks")
    end

    it "saves nothing and returns the course's errors" do
      result = update(:funding_type, { funding_type: "fee", can_sponsor_student_visa: false }, step: :visa_sponsorship)

      expect(result).to eq(success: false, errors: ["School experience required can only be required for salaried or apprenticeship courses"])
      expect(course.reload.funding).to eq("salary")
    end
  end
end
