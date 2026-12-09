# frozen_string_literal: true

require "rails_helper"

module Support
  describe UpdateProviderForm, type: :model do
    let(:provider) { create(:provider, :accredited_provider) }
    let(:update_provider_form) { described_class.new(provider, attributes:) }
    let(:attributes) { attributes_for(:provider, :accredited_provider) }

    subject { update_provider_form }

    describe "#save" do
      context "provider is changed from accredited_provider to not accredited_provider" do
        let(:attributes) { { accredited: false } }

        it "removes the accredited_provider_number" do
          expect { subject.save }.to change(provider.reload, :accredited_provider_number).from(provider.accredited_provider_number).to(nil)
        end
      end

      context "provider code" do
        let(:attributes) { { provider_code: } }
        let(:provider_code) { "Z99" }

        before { provider.update!(provider_code: "Q10") }

        it "saves a new provider code" do
          expect(subject.save).to be_truthy
          expect(subject.provider_code_updated?).to be true
          expect(provider.reload.provider_code).to eq("Z99")
        end

        it "saves a lower case provider code in upper case" do
          lower_case_form = described_class.new(provider, attributes: { provider_code: "z99" })

          expect(lower_case_form.save).to be_truthy
          expect(provider.reload.provider_code).to eq("Z99")
        end

        it "removes spaces from a provider code" do
          spaced_form = described_class.new(provider, attributes: { provider_code: "Z99 " })

          expect(spaced_form.save).to be_truthy
          expect(provider.reload.provider_code).to eq("Z99")
        end

        it "moves user notifications onto the new provider code" do
          user = create(:user)
          provider.users << user
          notification = create(:user_notification, user:, provider:, course_publish: true, course_update: true)

          expect(subject.save).to be_truthy
          expect(notification.reload.provider_code).to eq("Z99")
        end

        it "keeps a notification for another cycle that still uses the old code" do
          user = create(:user)
          provider.users << user
          earlier_provider = create(:provider, :previous_recruitment_cycle, provider_code: provider.provider_code)
          earlier_user = create(:user)
          earlier_provider.users << earlier_user
          earlier_notification = create(:user_notification, user: earlier_user, provider: earlier_provider, course_publish: true, course_update: false)
          current_notification = create(:user_notification, user:, provider:, course_publish: true, course_update: true)

          expect(subject.save).to be_truthy
          expect(earlier_notification.reload.provider_code).to eq("Q10")
          expect(current_notification.reload.provider_code).to eq("Q10")
          expect(UserNotification.where(user:, provider_code: "Z99", course_publish: true, course_update: true)).to exist
        end

        it "saves a new provider code when the provider only has a draft course" do
          create(:course, provider:)

          expect(subject.save).to be_truthy
          expect(provider.reload.provider_code).to eq("Z99")
        end

        it "does not save a new provider code when a course has been published" do
          create(:course, :published, provider:)

          expect(subject.save).to be_falsey
          expect(provider.reload.provider_code).to eq("Q10")
          expect(provider.errors[:provider_code]).to eq(["Provider code cannot be changed because this provider has had a published course"])
        end

        it "does not save a new provider code when a published course has been withdrawn" do
          create(:course, :withdrawn, provider:)

          expect(subject.save).to be_falsey
          expect(provider.reload.provider_code).to eq("Q10")
          expect(provider.errors[:provider_code]).to eq(["Provider code cannot be changed because this provider has had a published course"])
        end

        it "does not save a new provider code when a withdrawn course has been discarded" do
          create(:course, :withdrawn, provider:).discard

          expect(subject.save).to be_falsey
          expect(provider.reload.provider_code).to eq("Q10")
        end

        it "saves a new provider code when a training partner's course is not ratified by this provider" do
          training_provider = create(:provider, recruitment_cycle: provider.recruitment_cycle)
          create(:provider_partnership, accredited_provider: provider, training_provider:)
          create(:course, :published, :with_accrediting_provider, provider: training_provider)

          expect(subject.save).to be_truthy
          expect(provider.reload.provider_code).to eq("Z99")
        end

        it "does not save a new provider code when this provider ratifies a course run by a training partner" do
          training_provider = create(:provider, recruitment_cycle: provider.recruitment_cycle)
          create(:provider_partnership, accredited_provider: provider, training_provider:)
          create(:course, provider: training_provider, accredited_provider_code: provider.provider_code)

          expect(subject.save).to be_falsey
          expect(provider.reload.provider_code).to eq("Q10")
          expect(provider.errors[:provider_code]).to eq(["Provider code cannot be changed because this provider is ratifying a course run by a training partner"])
        end

        it "does not save a new provider code when accredited is cleared in the same change" do
          training_provider = create(:provider, recruitment_cycle: provider.recruitment_cycle)
          create(:provider_partnership, accredited_provider: provider, training_provider:)
          course = create(:course, provider: training_provider, accredited_provider_code: provider.provider_code)
          form = described_class.new(provider, attributes: { accredited: false, provider_code: "Z99" })

          expect(form.save).to be_falsey
          expect(provider.reload.provider_code).to eq("Q10")
          expect(provider.accredited).to be true
          expect(course.reload.accredited_provider_code).to eq("Q10")
        end

        it "does not save a new provider code when a course they ratify for a training partner has been withdrawn" do
          training_provider = create(:provider, recruitment_cycle: provider.recruitment_cycle)
          create(:provider_partnership, accredited_provider: provider, training_provider:)
          create(:course, :withdrawn, provider: training_provider, accredited_provider_code: provider.provider_code)

          expect(subject.save).to be_falsey
          expect(provider.reload.provider_code).to eq("Q10")
        end

        it "allows the provider to keep its current code" do
          provider.update!(provider_code: "Z99")
          expect(subject.save).to be_truthy
          expect(subject.provider_code_updated?).to be false
        end

        it "allows a code used by a provider in another recruitment cycle" do
          create(:provider, :next_recruitment_cycle, provider_code: "Z99")

          expect(subject.save).to be_truthy
          expect(provider.reload.provider_code).to eq("Z99")
        end

        it "does not save a code already used in this recruitment cycle" do
          create(:provider, recruitment_cycle: provider.recruitment_cycle, provider_code: "Z99")

          expect(subject.save).to be_falsey
          expect(provider.reload.provider_code).not_to eq("Z99")
          expect(provider.errors[:provider_code]).to eq(["Provider code already taken"])
        end

        it "does not save a code used by a discarded provider in this recruitment cycle" do
          create(:provider, :discarded, recruitment_cycle: provider.recruitment_cycle, provider_code: "Z99")

          expect(subject.save).to be_falsey
          expect(provider.errors[:provider_code]).to eq(["Provider code already taken"])
        end

        it "does not save a code that is not 3 characters" do
          invalid_form = described_class.new(provider, attributes: { provider_code: "Z9" })

          expect(invalid_form.save).to be_falsey
          expect(provider.errors[:provider_code]).to eq(["Provider code must be 3 characters"])
        end

        it "does not save a code with the wrong format" do
          invalid_form = described_class.new(provider, attributes: { provider_code: "abc" })

          expect(invalid_form.save).to be_falsey
          expect(provider.errors[:provider_code]).to eq(
            ["Enter a valid provider code. It must be exactly 3 characters with at least one number."],
          )
          expect(invalid_form.submitted_provider_code).to eq("abc")
        end
      end
    end
  end
end
