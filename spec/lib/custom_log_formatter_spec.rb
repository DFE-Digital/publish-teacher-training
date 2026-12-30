# frozen_string_literal: true

require "rails_helper"

RSpec.describe CustomLogFormatter do
  subject(:log_hash) { JSON.parse(described_class.new.call(log, logger), symbolize_names: true) }

  let(:log) { SemanticLogger::Log.new("Test", :info) }
  let(:logger) do
    SemanticLogger::Appender::File.new(
      "tmp/custom_log_formatter_spec.log",
      retry_count: 1,
      append: true,
      reopen_period: nil,
      reopen_count: 0,
      reopen_size: 0,
      encoding: Encoding::BINARY,
      exclusive_lock: false,
    )
  end

  # rails_semantic_logger's Active Job subscriber stores arguments as a JSON string.
  def solid_queue_arguments(*args)
    JSON.generate(args)
  end

  def parsed_arguments
    JSON.parse(log_hash[:payload][:arguments])
  end

  describe "structured job logs" do
    let(:output) { StringIO.new }
    let(:adapter) { ActiveJob::QueueAdapters::SolidQueueAdapter.new }

    around do |example|
      SemanticLogger.flush
      appender = SemanticLogger.add_appender(
        io: output,
        level: :info,
        formatter: described_class.new,
        filter: described_class.method(:include_log?),
      )
      example.run
    ensure
      SemanticLogger.remove_appender(appender)
    end

    def entries
      SemanticLogger.flush
      output.string.lines.map { |line| JSON.parse(line, symbolize_names: true) }
    end

    it "keeps request tags authoritative and filters parameters on ordinary messages" do
      SemanticLogger.tagged(request_id: "request-1") do
        Rails.logger.info(message: "Accepted", payload: { request_id: "other", method: "POST", params: { note: "private" } })
      end

      expect(entries).to include(
        a_hash_including(message: "Accepted", payload: a_hash_including(request_id: "request-1", params: {})),
      )
    end

    it "logs each enqueued provider job with its own identity and keeps the batch context" do
      allow(RolloverProviderJob).to receive(:queue_adapter).and_return(adapter)
      summary = DataHub::RolloverProcessSummary.start!
      summary.initialize_summary!
      batch = RolloverProvidersBatchJob.new(%w[A01 B02], 123, summary.id)

      SemanticLogger.tagged(request_id: "request-1") { batch.perform_now }

      children = SolidQueue::Job.where(class_name: "RolloverProviderJob").pluck(:active_job_id)
      expect(children.uniq.size).to eq(2)
      payloads = entries.pluck(:payload)
      enqueued = payloads.select { |payload| payload[:event_name] == "enqueue.active_job" }
      expect(enqueued.pluck(:job_id)).to match_array(children)
      expect(enqueued).to all(include(job_class: "RolloverProviderJob", request_id: "request-1"))
      expect(payloads).to include(
        a_hash_including(
          event_name: "perform.active_job",
          job_id: batch.job_id,
          job_class: "RolloverProvidersBatchJob",
          request_id: "request-1",
        ),
      )
    end

    context "when Notify rejects a delivery" do
      let(:recipient) { "private-recipient@example.invalid" }
      let(:failure) do
        response = instance_double(Net::HTTPResponse, code: "400", body: "Invalid address #{recipient} private-detail")
        Notifications::Client::BadRequestError.new(response)
      end

      before do
        client = instance_double(Notifications::Client)
        allow(Notifications::Client).to receive(:new).and_return(client)
        allow(client).to receive(:send_email).and_raise(failure)
      end

      it "logs one useful error without the recipient, job arguments or Notify response" do
        allow(ActionMailer::MailDeliveryJob).to receive(:queue_adapter).and_return(adapter)

        job = CandidateMailer.account_deleted(recipient).deliver_later
        expect { job.perform_now }.to raise_error(failure)

        records = entries
        expect(output.string).not_to include(recipient)
        expect(output.string).not_to include("private-detail")
        expect(records.pluck(:payload).pluck(:event_name)).to include("enqueue.active_job", "perform_start.active_job")
        expect(records.select { |record| record[:level] == "error" }).to contain_exactly(
          a_hash_including(
            message: "Notifications::Client::BadRequestError (HTTP 400)",
            exception: a_hash_including(name: failure.class.name, stack_trace: be_present),
            payload: a_hash_including(job_id: job.job_id, job_class: "ActionMailer::MailDeliveryJob"),
          ),
        )
        expect(failure.message).to include(recipient)
      end

      it "keeps a direct delivery error without the mail or addresses even with debug details" do
        allow(ActionMailer::Base.logger).to receive(:debug?).and_return(true)

        expect { CandidateMailer.account_deleted(recipient).deliver_now }.to raise_error(failure)

        errors = entries.select { |record| record[:level] == "error" }
        expect(errors.sole[:payload]).to include(event_name: "deliver.action_mailer", mailer: "CandidateMailer")
        expect(errors.sole[:payload]).not_to have_key(:mail)
        expect(output.string).not_to include(recipient)
        expect(output.string).not_to include("private-detail")
      end

      it "redacts a wrapped Notify error and its cause without hiding unrelated errors" do
        begin
          raise "Delivery failed: #{failure.message}", cause: failure
        rescue RuntimeError => e
          Rails.logger.error("Delivery failed", e)
        end
        Rails.logger.error("Another error", RuntimeError.new("normal diagnostic"))

        errors = entries.select { |record| record[:level] == "error" }
        expect(output.string).not_to include(recipient)
        expect(output.string).not_to include("private-detail")
        expect(errors.first.dig(:exception, :cause, :name)).to eq(failure.class.name)
        expect(errors.last.dig(:exception, :message)).to eq("normal diagnostic")
      end
    end
  end

  describe "Solid Queue argument redaction" do
    # Keys covered by filter_parameters and Mission Control's extra argument names.
    {
      email: "secret@example.com",
      email_address: "secret@example.com",
      token: "abc",
      password: "s3cret",
      secret: "shh",
      first_name: "Sam",
      last_name: "Johnson",
      code: "magic-link",
      data: { "nested" => true },
      body: "mail body",
      hidden_data: "x",
      headers: { "Authorization" => "Bearer x" },
    }.each do |key, value|
      it "redacts #{key} and leaves non-sensitive args" do
        log.message = "Performed TestJob::DispatcherCanaryJob"
        log.payload = {
          job_class: "TestJob::DispatcherCanaryJob",
          adapter: "SolidQueue",
          arguments: solid_queue_arguments({ key.to_s => value, "course_id" => 123 }),
        }

        expect(parsed_arguments).to eq(
          [{ key.to_s => "[REDACTED]", "course_id" => 123 }],
        )
        expect(log_hash[:payload][:job_class]).to eq("TestJob::DispatcherCanaryJob")
        expect(log_hash[:payload][:arguments]).to be_a(String)
      end
    end

    it "redacts an API key under a name the filters miss, with the same mask" do
      log.message = "Performed TestJob::DispatcherCanaryJob"
      log.payload = {
        job_class: "TestJob::DispatcherCanaryJob",
        adapter: "SolidQueue",
        arguments: solid_queue_arguments({ "note" => "#{APIKey::SECRET_PREFIX}#{'a' * 64}" }),
      }

      expect(parsed_arguments).to eq([{ "note" => "[REDACTED]" }])
    end

    it "leaves wholly non-sensitive arguments unredacted" do
      log.message = "Performed UpdateCourseSchoolsJob"
      log.payload = {
        job_class: "UpdateCourseSchoolsJob",
        adapter: "SolidQueue",
        arguments: solid_queue_arguments(42, %w[uuid-1 uuid-2]),
      }

      expect(parsed_arguments).to eq([42, %w[uuid-1 uuid-2]])
    end

    it "leaves non-JSON argument strings untouched" do
      log.message = "Performed SomeJob"
      log.payload = {
        job_class: "SomeJob",
        adapter: "SolidQueue",
        arguments: "not-json",
      }

      expect(log_hash[:payload][:arguments]).to eq("not-json")
    end
  end

  it "logs the full backtrace of an exception, gem frames included" do
    gem_frame = "#{Gem.loaded_specs['activerecord'].full_gem_path}/lib/active_record/relation.rb:1:in 'load'"
    app_frame = Rails.root.join("app/services/example_service.rb:12:in 'call'").to_s
    exception = StandardError.new("boom")
    exception.set_backtrace([gem_frame, app_frame])
    log.exception = exception

    expect(log_hash[:exception][:stack_trace]).to eq([gem_frame, app_frame])
  end

  it "does not redact arguments for non-Solid Queue adapters" do
    log.message = "Performed SomeJob"
    log.payload = {
      job_class: "SomeJob",
      adapter: "Sidekiq",
      arguments: solid_queue_arguments({ "email" => "secret@example.com" }),
    }

    expect(log_hash[:payload][:arguments]).to eq(
      solid_queue_arguments({ "email" => "secret@example.com" }),
    )
  end
end
