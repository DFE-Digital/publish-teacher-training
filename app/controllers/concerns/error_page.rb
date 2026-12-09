# frozen_string_literal: true

module ErrorPage
  extend ActiveSupport::Concern

  included do
    prepend_before_action :forget_session
    before_action :treat_feature_flags_as_off_without_database
    before_action :hide_banners
  end

  def internal_server_error(error = nil)
    return Sentry.capture_exception(error) if error && performed?

    super
  end

private

  def forget_session
    Current.session = nil
  end

  def treat_feature_flags_as_off_without_database
    FeatureFlag.preload_or_treat_all_as_off
  end

  def hide_banners
    @hide_banners = true
  end
end
