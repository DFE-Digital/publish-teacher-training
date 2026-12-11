# frozen_string_literal: true

# Runs every day. For each automated recruitment cycle email whose window is
# open, enqueues one RecruitmentCycleEmailJob for each recipient who has not
# had it yet. A missed day catches up the next day, and the sent table stops
# anyone getting the same email twice.
class SendRecruitmentCycleEmailsJob < ApplicationJob
  queue_as :low_priority
  without_auto_retry

  BATCH_SIZE = 500
  PUBLISH_REMINDER_BEFORE_FIND_OPENS = 2.weeks

  def perform
    current_cycle = RecruitmentCycle.current_recruitment_cycle
    next_cycle = current_cycle&.next

    if rollover_due?(next_cycle)
      enqueue(:rollover, next_cycle, RecruitmentCycleEmailRecipientsQuery)
    end

    if publish_reminder_due?(next_cycle)
      enqueue(:publish_reminder, next_cycle, PublishReminderRecipientsQuery)
    end

    if cycle_open_due?(current_cycle)
      enqueue(:cycle_open, current_cycle, RecruitmentCycleEmailRecipientsQuery)
    end
  end

private

  # Providers can see the next cycle from available_in_publish_from until it
  # becomes the current cycle, and the rollover can run before that date.
  def rollover_due?(cycle)
    return false if cycle.nil?

    RecruitmentCycle.upcoming_cycles_open_to_publish.exists?(id: cycle.id) && rollover_finished_into?(cycle)
  end

  # A process summary does not record its target cycle. A rollover that
  # started on or after the previous cycle opened can only be into this one.
  # Users of providers rolled over after a monitoring timeout are picked up
  # by later runs.
  def rollover_finished_into?(cycle)
    previous_cycle_opened = Find::CycleTimetable.find_opens(cycle.year.to_i - 1).beginning_of_day

    DataHub::RolloverProcessSummary.completed.where(started_at: previous_cycle_opened..).exists?
  end

  def publish_reminder_due?(cycle)
    return false unless dates_known?(cycle)

    find_opens = Find::CycleTimetable.find_opens(cycle.year.to_i)
    (find_opens - PUBLISH_REMINDER_BEFORE_FIND_OPENS...find_opens).cover?(Time.current)
  end

  # The week between Find opening and Apply opening.
  def cycle_open_due?(cycle)
    return false unless dates_known?(cycle)

    from, to = Find::CycleTimetable.phase_range(:apply_not_open_yet, cycle.year.to_i)
    (from...to).cover?(Time.current)
  end

  # Reading the dates of a cycle not in the timetable would raise and stop
  # the other emails, so that cycle is skipped.
  def dates_known?(cycle)
    cycle.present? && Find::CycleTimetable.dates_known?(cycle.year)
  end

  # Enqueues the email for each recipient the query finds who has not had it.
  def enqueue(kind, cycle, recipients_query)
    already_had_it = RecruitmentCycleEmail.where(recruitment_cycle: cycle, kind:).select(:user_id)
    user_ids = recipients_query.new(recruitment_cycle: cycle).call.where.not(id: already_had_it).pluck(:id)

    user_ids.each_slice(BATCH_SIZE) do |batch|
      jobs = batch.map { |user_id| RecruitmentCycleEmailJob.new(user_id, cycle.id, kind.to_s) }

      ActiveJob.perform_all_later(jobs)
    end
  end
end
