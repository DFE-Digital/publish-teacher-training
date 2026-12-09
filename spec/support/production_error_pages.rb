# frozen_string_literal: true

module ProductionErrorPages
  SHOW_EXCEPTIONS_KEYS = %w[action_dispatch.show_exceptions action_dispatch.show_detailed_exceptions].freeze

  def with_production_error_pages
    env_config = Rails.application.env_config
    original = env_config.slice(*SHOW_EXCEPTIONS_KEYS)
    env_config.merge!(SHOW_EXCEPTIONS_KEYS.zip([:all, false]).to_h)
    allow(Rails.env).to receive(:test?).and_return(false)

    yield
  ensure
    env_config.merge!(original)
  end

  def with_database_unreachable(dropping_on: nil, &)
    armed = true
    unreachable = dropping_on.nil?
    allow(ActiveRecord::Base.lease_connection).to receive(:with_raw_connection).and_wrap_original do |original, *args, **kwargs, &block|
      raise ActiveRecord::ConnectionNotEstablished, "connection to server failed" if unreachable

      original.call(*args, **kwargs, &block)
    end

    if dropping_on
      receiver, method = dropping_on
      allow(receiver).to receive(method).and_wrap_original do |original, *args, **kwargs, &block|
        next original.call(*args, **kwargs, &block) unless armed

        unreachable = true
        raise ActiveRecord::ConnectionNotEstablished, "connection to server failed"
      end
    end

    with_production_error_pages(&)
  ensure
    armed = false
    unreachable = false
  end
end

RSpec.configure do |config|
  config.include ProductionErrorPages, type: :request
end
