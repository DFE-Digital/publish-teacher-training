# frozen_string_literal: true

require "rails_helper"

RSpec.describe SendRecruitmentCycleEmailsJob do
  it_behaves_like "a Solid Queue job", queue: "low_priority"

  describe "#perform" do
    describe "the rollover email" do
      let(:next_cycle) do
        find_or_create(:recruitment_cycle, :next).tap do |cycle|
          cycle.update!(available_in_publish_from: Date.current - 1.day)
        end
      end
      let!(:user) { create(:user, providers: [create(:provider, recruitment_cycle: next_cycle)]) }

      before { create(:rollover_process_summary, :finished, :with_results) }

      it "enqueues an email for each recipient in the next cycle" do
        expect { described_class.perform_now }
          .to have_enqueued_job(RecruitmentCycleEmailJob).with(user.id, next_cycle.id, "rollover")
      end

      it "does not enqueue before the next cycle is available in Publish" do
        next_cycle.update!(available_in_publish_from: Date.current + 1.day)

        expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
      end

      it "does not enqueue while the rollover is still running" do
        DataHub::RolloverProcessSummary.update_all(status: "started")

        expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
      end

      it "counts a rollover whose monitoring timed out once every provider is processed" do
        DataHub::RolloverProcessSummary.delete_all
        create(:rollover_process_summary, :with_results, :with_timeout, status: "failed")

        expect { described_class.perform_now }
          .to have_enqueued_job(RecruitmentCycleEmailJob).with(user.id, next_cycle.id, "rollover")
      end

      it "does not count a rollover whose monitoring timed out with providers still to process" do
        DataHub::RolloverProcessSummary.delete_all
        create(
          :rollover_process_summary,
          :with_timeout,
          status: "failed",
          short_summary: { "total_providers" => 6, "providers_rolled_over" => 3, "providers_skipped" => 1, "providers_errored" => 1 },
        )

        expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
      end

      it "does not count a rollover that failed for another reason" do
        DataHub::RolloverProcessSummary.delete_all
        create(:rollover_process_summary, :failed, :with_results)

        expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
      end

      it "does not count a rollover that started before the current cycle opened" do
        DataHub::RolloverProcessSummary.update_all(started_at: 1.day.before(find_opens))

        expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
      end

      it "does not enqueue for a user who already had the email" do
        create(:recruitment_cycle_email, user:, recruitment_cycle: next_cycle, kind: "rollover")

        expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
      end
    end

    describe "the publish reminder" do
      let(:next_cycle) do
        find_or_create(:recruitment_cycle, :next).tap do |cycle|
          cycle.update!(available_in_publish_from: Date.current - 1.day)
        end
      end
      let(:provider) { create(:provider, recruitment_cycle: next_cycle) }
      let!(:user) { create(:user, providers: [provider]) }

      before { create(:course, :draft_enrichment, provider:) }

      context "on the reminder date", travel: 1.hour.after(2.weeks.before(find_opens(Find::CycleTimetable.next_year))) do
        it "enqueues an email for each user with a draft or rolled over course" do
          expect { described_class.perform_now }
            .to have_enqueued_job(RecruitmentCycleEmailJob).with(user.id, next_cycle.id, "publish_reminder")
        end

        it "does not enqueue for a user who already had the email" do
          create(:recruitment_cycle_email, user:, recruitment_cycle: next_cycle, kind: "publish_reminder")

          expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
        end

        it "does not enqueue before the next cycle is available in Publish" do
          next_cycle.update!(available_in_publish_from: Date.current + 1.day)

          expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
        end
      end

      context "before the reminder date", travel: 1.day.before(2.weeks.before(find_opens(Find::CycleTimetable.next_year))) do
        it "enqueues nothing" do
          expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
        end
      end
    end

    describe "the cycle open email" do
      let!(:user) { create(:user, providers: [create(:provider)]) }

      context "when Find has opened", travel: 1.hour.after(find_opens) do
        it "enqueues an email for each recipient in the current cycle" do
          cycle = RecruitmentCycle.current

          expect { described_class.perform_now }
            .to have_enqueued_job(RecruitmentCycleEmailJob).with(user.id, cycle.id, "cycle_open")
        end

        it "still enqueues when the next cycle has no dates in the timetable" do
          next_year = Find::CycleTimetable.next_year
          find_or_create(:recruitment_cycle, year: next_year)
          stub_const("Find::CycleTimetable::CYCLE_DATES", Find::CycleTimetable::CYCLE_DATES.except(next_year))

          expect { described_class.perform_now }
            .to have_enqueued_job(RecruitmentCycleEmailJob).with(user.id, RecruitmentCycle.current.id, "cycle_open")
        end
      end

      context "when Apply has opened", travel: 1.hour.after(apply_opens) do
        it "enqueues nothing" do
          expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
        end
      end
    end

    it "enqueues nothing mid cycle with no rollover" do
      create(:user, providers: [create(:provider)])

      expect { described_class.perform_now }.not_to have_enqueued_job(RecruitmentCycleEmailJob)
    end
  end
end
