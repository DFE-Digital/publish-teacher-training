# frozen_string_literal: true

require "rails_helper"

RSpec.describe RetargetUserNotifications do
  let(:provider) { create(:provider, provider_code: "Q10") }
  let(:user) { create(:user) }
  let(:new_code_provider) { create(:provider, provider_code: "Z99") }

  before do
    new_code_provider
    provider.users << user
  end

  def retarget
    described_class.call(provider:, old_code: "Q10", new_code: "Z99")
  end

  it "moves notifications onto the new code when nothing else uses the old one" do
    notification = create(:user_notification, user:, provider:, course_publish: true, course_update: true)

    retarget

    expect(notification.reload.provider_code).to eq("Z99")
  end

  it "copies this provider's notifications when another provider still uses the old code" do
    earlier_provider = create(:provider, :previous_recruitment_cycle, provider_code: "Q10")
    notification = create(:user_notification, user:, provider:, course_publish: true, course_update: false)
    other_user = create(:user)
    other_notification = create(:user_notification, user: other_user, provider: earlier_provider, course_publish: true, course_update: true)

    retarget

    expect(notification.reload.provider_code).to eq("Q10")
    expect(other_notification.reload.provider_code).to eq("Q10")
    expect(UserNotification.where(user:, provider_code: "Z99", course_publish: true, course_update: false)).to exist
  end

  it "removes the old notification when the user is already notified on the new code" do
    create(:user_notification, user:, provider: new_code_provider, course_publish: true, course_update: true)
    old_notification = create(:user_notification, user:, provider:, course_publish: true, course_update: true)

    retarget

    expect(UserNotification.where(id: old_notification.id)).not_to exist
    expect(UserNotification.where(user:, provider_code: "Z99")).to exist
  end
end
