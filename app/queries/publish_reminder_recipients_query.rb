# frozen_string_literal: true

# Recipients of the publish reminder: users with permission on at least one
# kept provider in the cycle that has a kept draft or rolled over course.
# Providers that only accredit or ratify other providers' courses have no
# courses of their own, so they are left out.
class PublishReminderRecipientsQuery
  UNPUBLISHED_CONTENT_STATUSES = %w[draft rolled_over].freeze

  def initialize(recruitment_cycle:)
    @recruitment_cycle = recruitment_cycle
  end

  def call
    RecruitmentCycleEmailRecipientsQuery
      .new(recruitment_cycle: @recruitment_cycle)
      .call
      .where(id: UserPermission.where(provider_id: unpublished_courses.select(:provider_id)).select(:user_id))
  end

private

  # Kept draft or rolled over courses of kept providers in the cycle.
  def unpublished_courses
    courses = Course.kept.where(provider_id: @recruitment_cycle.providers.select(:id))

    Publish::Courses::Query.with_content_status(courses, UNPUBLISHED_CONTENT_STATUSES)
  end
end
