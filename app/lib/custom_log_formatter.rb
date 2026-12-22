# frozen_string_literal: true

class CustomLogFormatter < SemanticLogger::Formatters::Json
  REDACTED = "[REDACTED]"

  def self.include_log?(log)
    return false if log.name == "DfE::Analytics::SendEvents"
    return true unless log.payload.is_a?(Hash) && log.payload[:event_name] == "deliver.action_mailer"
    return true unless log.exception.is_a?(Notifications::Client::RequestError)

    # MailDeliveryJob reports the same Notify failure with the job ID and queue.
    log.named_tags[:job_class] != "ActionMailer::MailDeliveryJob"
  end

  def call(log, logger)
    super

    format_job_data
    format_exception
    format_backtrace
    remove_mail_details
    format_payload_with_named_tags
    remove_post_params
    redact_solid_queue_arguments

    hash.to_json
  end

private

  def default_backtrace_cleaner
    false
  end

  def format_payload_with_named_tags
    # A child enqueue has its own job ID and class, while the tags describe the parent.
    hash[:payload] = (hash[:payload] || {}).merge(log.named_tags) do |key, value, tag|
      key.in?(%i[job_id job_class]) ? value : tag
    end
    hash.delete(:named_tags)
  end

  def format_job_data
    hash[:job_id] = RequestStore.store[:job_id] if RequestStore.store[:job_id].present?
    hash[:job_queue] = RequestStore.store[:job_queue] if RequestStore.store[:job_queue].present?
  end

  def format_exception
    exception_message = hash.dig(:exception, :message)
    return if exception_message.nil?

    if (error = notify_error)
      # Notify's response can contain the recipient, and a wrapper can repeat it.
      redact_exception_chain(hash[:exception])
      hash[:message] = "#{error.class} (HTTP #{error.code})"
    else
      hash[:message] = "Exception occured: #{exception_message}"
    end
  end

  def notify_error
    log.each_exception { |error, _depth| return error if error.is_a?(Notifications::Client::RequestError) }
    nil
  end

  def redact_exception_chain(exception)
    exception[:message] = REDACTED
    exception.delete(:details)
    redact_exception_chain(exception[:cause]) if exception[:cause]
  end

  def format_backtrace
    return unless hash[:message]&.start_with?("/")

    message_lines = hash[:message].split("\n")
    return unless message_lines.all? { |line| line.start_with?("/") }

    hash[:backtrace] = hash[:message]
    hash[:message] = "Exception occured: #{message_lines.first}"
  end

  def remove_mail_details
    return unless hash.dig(:payload, :event_name) == "deliver.action_mailer"

    # Debug logging adds the encoded message and addresses to the delivery event.
    hash[:payload] = hash[:payload].slice(:event_name, :mailer, :message_id, :perform_deliveries, :date)
  end

  def remove_post_params
    return unless method_is_post_or_put_or_patch? && hash.dig(:payload, :params).present?

    hash[:payload][:params].clear
  end

  def redact_solid_queue_arguments
    return if hash.dig(:payload, :adapter).blank? || hash.dig(:payload, :arguments).blank?
    return unless hash.dig(:payload, :adapter).include?("SolidQueue")

    hash[:payload][:arguments] = filter_job_arguments(hash[:payload][:arguments])
  end

  def filter_job_arguments(value)
    case value
    when Array
      value.map { |item| filter_job_arguments(item) }
    when Hash
      job_argument_filter.filter(value)
    when String
      filter_json_job_arguments(value)
    else
      value
    end
  end

  # rails_semantic_logger stores Active Job arguments as a JSON string.
  def filter_json_job_arguments(value)
    filtered = filter_job_arguments(JSON.parse(value))
    JSON.pretty_generate(filtered)
  rescue JSON::ParserError
    value
  end

  def job_argument_filter
    @job_argument_filter ||= ActiveSupport::ParameterFilter.new(
      [->(_key, value) { APIKeySecret.mask(value, with: REDACTED) }] +
        Rails.application.config.filter_parameters +
        %i[email_address code data body hidden_data headers],
      mask: REDACTED,
    )
  end

  def method_is_post_or_put_or_patch?
    hash.dig(:payload, :method).in?(%w[PUT POST PATCH])
  end
end
