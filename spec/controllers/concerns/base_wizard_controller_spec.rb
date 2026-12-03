# frozen_string_literal: true

require "rails_helper"

RSpec.describe BaseWizardController do
  subject(:controller) { test_class.new }

  let(:test_class) do
    Class.new do
      def self.before_actions = @before_actions ||= []
      def self.before_action(*args) = before_actions << args
      def self.helper_method(*); end

      include BaseWizardController

      attr_accessor :redirected_to
      attr_writer :wizard

      def flash = @flash ||= {}

      def redirect_to(path)
        self.redirected_to = path
      end

      def wizard_success_message = "Done"

      # An override that reads the wizard's answers.
      def wizard_completed_path = "/done/#{wizard.answer}"
    end
  end

  let(:wizard) do
    Struct.new(:answer) {
      def clear_state
        self.answer = nil
      end
    }.new("ada")
  end

  it "keeps the wizard and its step readers private" do
    expect(test_class.private_method_defined?(:wizard)).to be(true)
    expect(test_class.private_method_defined?(:current_step)).to be(true)
    expect(test_class.private_method_defined?(:current_step_name)).to be(true)
  end

  it "redirects to the first step that is not valid on show only, so a check answers submit shows its own errors" do
    expect(test_class.before_actions).to include([:redirect_to_first_invalid_step, { only: :show }])
  end

  describe "#redirect_to_first_invalid_step" do
    let(:wizard) do
      Struct.new(:valid_path_to_current_step?) {
        def first_invalid_step_path = "/wizard/key/first"
      }.new(valid_path)
    end

    before do
      controller.wizard = wizard
      controller.send(:redirect_to_first_invalid_step)
    end

    context "when every step before the current step is valid" do
      let(:valid_path) { true }

      it "does not redirect" do
        expect(controller.redirected_to).to be_nil
      end
    end

    context "when a step before the current step is not valid" do
      let(:valid_path) { false }

      it "redirects to the first step that is not valid" do
        expect(controller.redirected_to).to eq("/wizard/key/first")
      end
    end
  end

  describe "#complete" do
    before do
      controller.wizard = wizard
      controller.send(:complete)
    end

    it "builds the completed path before it clears the answers" do
      expect(controller.redirected_to).to eq("/done/ada")
    end

    it "clears the answers" do
      expect(wizard.answer).to be_nil
    end

    it "shows the success message" do
      expect(controller.flash[:success]).to eq("Done")
    end
  end
end
