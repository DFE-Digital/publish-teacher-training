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

      attr_accessor :redirected_to, :rendered, :params, :current_user
      attr_writer :wizard

      def flash = @flash ||= {}

      def redirect_to(path)
        self.redirected_to = path
      end

      def render(*args)
        self.rendered = args
      end

      def wizard_success_message = "Done"

      def t(key) = "translated #{key}"

      # An override that reads the wizard's answers.
      def wizard_completed_path = "/done/#{wizard.answer}"
    end
  end

  let(:wizard) do
    Struct.new(:answer) {
      def finish_journey
        self.answer = nil
      end
    }.new("ada")
  end

  it "keeps the wizard and its step readers private" do
    expect(test_class.private_method_defined?(:wizard)).to be(true)
    expect(test_class.private_method_defined?(:current_step)).to be(true)
    expect(test_class.private_method_defined?(:current_step_name)).to be(true)
  end

  it "authorizes first, on every action, before the wizard is built" do
    expect(test_class.before_actions.first).to eq([:authorize_wizard])
  end

  it "raises when the controller does not define authorize_wizard" do
    expect { controller.send(:authorize_wizard) }
      .to raise_error(NotImplementedError, /must implement #authorize_wizard/)
  end

  it "redirects to the first step that is not valid on show only, so a check answers submit shows its own errors" do
    expect(test_class.before_actions).to include([:redirect_to_first_invalid_step, { only: :show }])
  end

  it "exits an expired journey on show and update, before the step redirect" do
    names = test_class.before_actions.map(&:first)

    expect(test_class.before_actions).to include([:exit_expired_journey, { except: :new }])
    expect(names.index(:exit_expired_journey)).to be < names.index(:redirect_to_first_invalid_step)
  end

  describe "#wizard_owner" do
    it "is the current user's id, so the answers belong to that user" do
      controller.current_user = Struct.new(:id).new(42)

      expect(controller.send(:wizard_owner)).to eq(42)
    end
  end

  describe "#exit_expired_journey" do
    let(:wizard) { instance_double(BaseWizard, completed?: completed, answers_expired?: expired, exit_path: "/exit") }
    let(:completed) { false }

    before do
      controller.wizard = wizard
      controller.send(:exit_expired_journey)
    end

    context "when the answers are gone" do
      let(:expired) { true }

      it "goes to the exit page with a message to start again" do
        expect(controller.redirected_to).to eq("/exit")
        expect(controller.flash[:warning]).to eq("translated base_wizard.answers_expired")
      end
    end

    context "when the journey is finished" do
      let(:completed) { true }
      let(:expired) { false }

      it "goes to the exit page with no message" do
        expect(controller.redirected_to).to eq("/exit")
        expect(controller.flash).to be_empty
      end
    end

    context "when the answers are saved" do
      let(:expired) { false }

      it "does not redirect" do
        expect(controller.redirected_to).to be_nil
        expect(controller.flash).to be_empty
      end
    end
  end

  describe "#redirect_to_first_invalid_step" do
    let(:wizard) do
      Struct.new(:valid_path_to_current_step?, :final_step?, :answered) {
        def invalid_steps = [Struct.new(:step_id).new(:first)]

        def step_data_exists?(step_id) = answered && step_id == :first

        def invalid_step_path(step_id, show_errors: false)
          show_errors ? "/wizard/key/#{step_id}?show_errors=true" : "/wizard/key/#{step_id}"
        end
      }.new(valid_path, final_step, answered)
    end
    let(:final_step) { false }
    let(:answered) { false }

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

    context "when check answers opens and a saved answer is no longer valid" do
      let(:valid_path) { false }
      let(:final_step) { true }
      let(:answered) { true }

      it "redirects to the step with its errors shown" do
        expect(controller.redirected_to).to eq("/wizard/key/first?show_errors=true")
      end
    end

    context "when check answers opens and a step was never answered" do
      let(:valid_path) { false }
      let(:final_step) { true }

      it "redirects to the step without errors" do
        expect(controller.redirected_to).to eq("/wizard/key/first")
      end
    end

    context "when a form step opens and a saved answer is no longer valid" do
      let(:valid_path) { false }
      let(:answered) { true }

      it "redirects to the step without errors" do
        expect(controller.redirected_to).to eq("/wizard/key/first")
      end
    end
  end

  describe "#show" do
    let(:step) { instance_double(BaseWizard::CheckAnswers, valid?: true) }
    let(:wizard) { instance_double(BaseWizard, current_step: step) }

    before { controller.wizard = wizard }

    it "shows the step errors with show_errors" do
      controller.params = ActionController::Parameters.new(show_errors: "true")
      controller.show

      expect(step).to have_received(:valid?)
    end

    it "does not validate the step without show_errors" do
      controller.params = ActionController::Parameters.new
      controller.show

      expect(step).not_to have_received(:valid?)
    end
  end

  describe "#update on check answers" do
    let(:wizard) do
      instance_double(
        BaseWizard,
        save_current_step: false,
        step_id_from_errors: step_id,
        invalid_step_path: "/wizard/key/second?show_errors=true",
      )
    end

    before do
      controller.wizard = wizard
      controller.update
    end

    context "when an answer is no longer valid" do
      let(:step_id) { :second }

      it "goes to the step of that answer, with its errors shown" do
        expect(wizard).to have_received(:invalid_step_path).with(:second, show_errors: true)
        expect(controller.redirected_to).to eq("/wizard/key/second?show_errors=true")
      end
    end

    context "when every answer is valid but the commit fails" do
      let(:step_id) { nil }

      it "shows check answers again with its errors" do
        expect(controller.redirected_to).to be_nil
        expect(controller.rendered).to eq(["base_wizards/show", { status: :unprocessable_content }])
      end
    end
  end

  describe "#complete" do
    before do
      controller.wizard = wizard
      controller.send(:complete)
    end

    it "builds the completed path before it replaces the answers" do
      expect(controller.redirected_to).to eq("/done/ada")
    end

    it "replaces the answers with the completed marker" do
      expect(wizard.answer).to be_nil
    end

    it "shows the success message" do
      expect(controller.flash[:success]).to eq("Done")
    end
  end
end
