# frozen_string_literal: true

ActionMailer::Base.add_delivery_method :govuk_notify, GovukNotifyRails::Delivery, api_key: Settings.govuk_notify.api_key

# Mailers can receive the recipient as a positional argument, without a key to filter.
ActionMailer::MailDeliveryJob.log_arguments = false
