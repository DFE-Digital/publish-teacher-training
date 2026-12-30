# frozen_string_literal: true

require "rails_helper"

RSpec.describe RecruitmentCycleEmailJob do
  it_behaves_like "a Solid Queue job", queue: "mailers"

  it "runs after other mail on the queue" do
    expect(described_class.new.priority).to be > 0
  end

  describe "#perform" do
    let(:recruitment_cycle) { find_or_create(:recruitment_cycle) }
    let(:user) { create(:user) }
    let(:mail) { instance_double(ActionMailer::MessageDelivery, message: true, deliver_now: true) }

    before do
      allow(Users::RecruitmentCycleMailer).to receive_messages(rollover: mail, publish_reminder: mail, cycle_open: mail)
    end

    RecruitmentCycleEmail.kinds.each_key do |kind|
      it "sends the #{kind} email and records it" do
        described_class.perform_now(user.id, recruitment_cycle.id, kind)

        expect(Users::RecruitmentCycleMailer).to have_received(kind).with(user:, recruitment_cycle:)
        expect(mail).to have_received(:deliver_now)
        expect(RecruitmentCycleEmail.find_by(user:, recruitment_cycle:, kind:).sent_at).to be_present
      end
    end

    it "does not send the same email twice" do
      create(:recruitment_cycle_email, user:, recruitment_cycle:, kind: "rollover")

      described_class.perform_now(user.id, recruitment_cycle.id, "rollover")

      expect(mail).not_to have_received(:deliver_now)
    end

    it "sends a different kind of email for the same cycle" do
      create(:recruitment_cycle_email, user:, recruitment_cycle:, kind: "rollover")

      described_class.perform_now(user.id, recruitment_cycle.id, "cycle_open")

      expect(mail).to have_received(:deliver_now)
    end

    it "keeps the claim when Notify may have sent the email" do
      allow(mail).to receive(:deliver_now).and_raise(Net::ReadTimeout)

      expect { described_class.perform_now(user.id, recruitment_cycle.id, "rollover") }
        .to raise_error(Net::ReadTimeout)

      claim = RecruitmentCycleEmail.find_by(user:, recruitment_cycle:, kind: "rollover")
      expect(claim.sent_at).to be_nil
    end

    it "removes the claim and retries when the request did not reach Notify" do
      allow(mail).to receive(:deliver_now).and_raise(Net::OpenTimeout)

      described_class.perform_now(user.id, recruitment_cycle.id, "rollover")

      expect(RecruitmentCycleEmail.count).to eq(0)
      expect(described_class).to have_been_enqueued.with(user.id, recruitment_cycle.id, "rollover")
    end

    it "removes the claim when Notify refuses the request" do
      response = Struct.new(:code, :body).new(400, "Template not found")
      allow(mail).to receive(:deliver_now).and_raise(Notifications::Client::BadRequestError.new(response))

      expect { described_class.perform_now(user.id, recruitment_cycle.id, "rollover") }
        .to raise_error(Notifications::Client::BadRequestError)

      expect(RecruitmentCycleEmail.count).to eq(0)
      expect(described_class).not_to have_been_enqueued
    end

    it "does not claim the email when the mailer fails" do
      allow(mail).to receive(:message).and_raise(NoMethodError)

      expect { described_class.perform_now(user.id, recruitment_cycle.id, "rollover") }
        .to raise_error(NoMethodError)

      expect(RecruitmentCycleEmail.count).to eq(0)
      expect(mail).not_to have_received(:deliver_now)
    end

    it "retries after a deadlock while claiming the email" do
      allow(RecruitmentCycleEmail).to receive(:create!).and_raise(ActiveRecord::Deadlocked)

      described_class.perform_now(user.id, recruitment_cycle.id, "rollover")

      expect(mail).not_to have_received(:deliver_now)
      expect(described_class).to have_been_enqueued.with(user.id, recruitment_cycle.id, "rollover")
    end

    it "does not send when an earlier send did not finish" do
      create(:recruitment_cycle_email, user:, recruitment_cycle:, kind: "rollover", sent_at: nil)

      described_class.perform_now(user.id, recruitment_cycle.id, "rollover")

      expect(mail).not_to have_received(:deliver_now)
    end

    it "does nothing when the user no longer exists" do
      expect { described_class.perform_now(0, recruitment_cycle.id, "rollover") }.not_to raise_error
      expect(mail).not_to have_received(:deliver_now)
    end

    it "raises for an unknown kind" do
      expect { described_class.perform_now(user.id, recruitment_cycle.id, "unknown") }
        .to raise_error(ArgumentError, /Unknown recruitment cycle email kind/)
    end
  end
end
