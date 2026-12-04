require "rails_helper"

RSpec.describe Candidate, type: :model do
  describe "validates email_address" do
    it "validates email_address" do
      candidate = build(:candidate, email_address: "bademail")
      candidate.validate

      expect(candidate.errors.full_messages).to include("Email address Enter an email address in the correct format, like name@example.com")
    end

    it "normalizes the users email address" do
      email_address = "  withpaddingANDuppercase@email.com"
      candidate = build(:candidate, email_address:)
      candidate.save

      expect(candidate.reload.email_address).to eq("withpaddinganduppercase@email.com")
    end
  end

  describe "associations" do
    it { is_expected.to have_many(:saved_courses).dependent(:destroy) }
    it { is_expected.to have_many(:saved_course_records).through(:saved_courses).source(:course) }
    it { is_expected.to have_many(:recent_searches).dependent(:destroy) }

    it "can have many saved courses through saved_course_records" do
      candidate = create(:candidate)

      course1 = create(:course)
      course2 = create(:course)

      create(:saved_course, candidate:, course: course1)
      create(:saved_course, candidate:, course: course2)

      expect(candidate.saved_courses.count).to eq(2)
      expect(candidate.saved_course_records).to contain_exactly(course1, course2)
    end

    it "destroys associated saved_courses when the candidate is destroyed" do
      candidate = create(:candidate)
      course = create(:course)

      create(:saved_course, candidate:, course:)

      expect {
        candidate.destroy
      }.to change(SavedCourse, :count).by(-1)
    end
  end

  describe "#saved_courses_without_withdrawn" do
    it "returns saved courses excluding withdrawn courses" do
      candidate = create(:candidate)
      active_saved_course = create(:saved_course, candidate:, course: create(:course, :published, :with_full_time_sites))
      create(:saved_course, candidate:, course: create(:course, :withdrawn))

      expect(candidate.saved_courses_without_withdrawn).to contain_exactly(active_saved_course)
    end
  end

  describe "logged in" do
    it "has a session and authentication" do
      candidate = build(:candidate, :logged_in)
      expect(candidate.sessions.first).to be_a(Session)
      expect(candidate.authentications.first).to be_a(Authentication)
    end
  end

  describe ".lock_for_sign_in", :commits_data, :no_default_recycle do
    self.use_transactional_tests = false

    let!(:candidate) { create(:candidate) }

    after do
      Audited.audit_class.where(auditable_type: "Candidate", auditable_id: candidate.id).delete_all
      described_class.where(id: candidate.id).delete_all
    end

    it "lets two sign-ins holding the same candidate both update it" do
      first_locked = Concurrent::Event.new

      sign_ins = %w[first@example.com second@example.com].map.with_index do |email_address, index|
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            first_locked.wait(10) unless index.zero?
            described_class.transaction do
              described_class.lock_for_sign_in(candidate.id).tap { first_locked.set }
              sleep 0.2
              described_class.find(candidate.id).update!(email_address:)
            end
          end
        end
      end

      expect { sign_ins.each(&:value) }.not_to raise_error
    end
  end

  describe ".search" do
    it "returns all candidates when query is blank" do
      candidate_one = create(:candidate, email_address: "alpha@example.com")
      candidate_two = create(:candidate, email_address: "beta@example.com")

      expect(described_class.search(nil)).to contain_exactly(candidate_one, candidate_two)
      expect(described_class.search("")).to contain_exactly(candidate_one, candidate_two)
      expect(described_class.search("   ")).to contain_exactly(candidate_one, candidate_two)
    end

    it "performs a case-insensitive partial match on email_address" do
      match_1 = create(:candidate, email_address: "user.one@example.com")
      match_2 = create(:candidate, email_address: "two+one@example.org")
      _other = create(:candidate, email_address: "random@elsewhere.net")

      results = described_class.search("ONE")
      expect(results).to contain_exactly(match_1, match_2)
    end

    it "escapes SQL LIKE wildcards so they are treated literally" do
      percent = create(:candidate, email_address: "percent%user@example.com")
      under = create(:candidate, email_address: "under_score@example.com")
      plain = create(:candidate, email_address: "plain@example.com")

      expect(described_class.search("percent%user")).to contain_exactly(percent)
      expect(described_class.search("under_score")).to contain_exactly(under)
      expect(described_class.search("plain")).to contain_exactly(plain)
    end
  end
end
