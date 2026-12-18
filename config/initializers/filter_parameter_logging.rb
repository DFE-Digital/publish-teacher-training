# frozen_string_literal: true

# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += %i[
  passw email secret token _key key_digest crypt salt certificate otp ssn password email first_name last_name
]
Rails.application.config.filter_parameters += %i[fee_schedule additional_fees financial_support]

Rails.application.config.filter_parameters << ->(_key, value) { APIKeySecret.mask(value) }
