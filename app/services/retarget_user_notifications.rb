# frozen_string_literal: true

class RetargetUserNotifications
  include ServicePattern

  def initialize(provider:, old_code:, new_code:)
    @provider = provider
    @old_code = old_code
    @new_code = new_code
  end

  def call
    notifications.find_each do |notification|
      already_notified = UserNotification.exists?(user_id: notification.user_id, provider_code: new_code)

      if already_notified
        notification.destroy! unless old_code_still_used?
      elsif old_code_still_used?
        notification.dup.update!(provider_code: new_code)
      else
        notification.update!(provider_code: new_code)
      end
    end
  end

private

  attr_reader :provider, :old_code, :new_code

  def notifications
    scope = UserNotification.where(provider_code: old_code)
    return scope unless old_code_still_used?

    scope.where(user_id: provider.user_permissions.select(:user_id))
  end

  def old_code_still_used?
    return @old_code_still_used unless @old_code_still_used.nil?

    @old_code_still_used = Provider.with_discarded.where(provider_code: old_code).where.not(id: provider.id).exists?
  end
end
