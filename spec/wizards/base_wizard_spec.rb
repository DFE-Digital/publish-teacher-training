# frozen_string_literal: true

require "rails_helper"

RSpec.describe BaseWizard, type: :wizard do
  let(:state_key) { "spec-state-key" }
  let(:context) { { year: "2027" } }
  let(:owner) { "user-1" }

  before do
    stub_const("BaseWizardSpecFirst", Class.new do
      include DfE::Wizard::Step

      attribute :name, :string
      validates :name, presence: true

      def self.permitted_params = %i[name]
    end)

    stub_const("BaseWizardSpecSecond", Class.new do
      include DfE::Wizard::Step

      attribute :colour, :string
      validates :colour, presence: true

      def self.permitted_params = %i[colour]
    end)

    stub_const("BaseWizardSpecCommit", Class.new do
      def initialize(repository:, step:) # rubocop:disable Lint/UnusedMethodArgument
        @wizard = step.wizard
      end

      def execute
        @wizard.committed = true
        { success: true }
      end
    end)

    stub_const("BaseWizardSpecWizard", Class.new(described_class) do
      step :first, BaseWizardSpecFirst
      step :second, BaseWizardSpecSecond
      commit_with BaseWizardSpecCommit

      attr_accessor :committed

      def build_step_path(_helpers, step_id, **options)
        ["/wizard/#{state_key}/#{step_id}", options.to_query.presence].compact.join("?")
      end

      def build_exit_path(_helpers) = "/exit"
    end)
  end

  after { Rails.cache.clear }

  def wizard_on(step, params = {})
    build_wizard(step, current_step_params: ActionController::Parameters.new(params))
  end

  # A wizard with no request params, for a different class, owner or
  # state key. wizard_on takes no keywords, so its params hash is not read
  # as keywords.
  def build_wizard(step, wizard_class: BaseWizardSpecWizard, **overrides)
    wizard_class.new(
      state_key:,
      context:,
      owner:,
      current_step: step,
      current_step_params: ActionController::Parameters.new,
      **overrides,
    )
  end

  def save(step, attributes)
    expect(wizard_on(step, step => attributes).save_current_step).to be(true)
  end

  def save_every_step
    save(:first, name: "Ada")
    save(:second, colour: "blue")
  end

  describe ".start" do
    it "starts a new journey on the first step" do
      wizard = BaseWizardSpecWizard.start(context:, owner:)

      expect(wizard.current_step_name).to eq(:first)
      expect(wizard.state_key).to be_present
      expect(wizard.current_step_path).to eq("/wizard/#{wizard.state_key}/first")
    end
  end

  describe ".step" do
    it "raises when a step reuses an attribute name from another step" do
      stub_const("BaseWizardSpecOtherName", Class.new do
        include DfE::Wizard::Step

        attribute :name, :string
      end)

      expect {
        Class.new(BaseWizardSpecWizard) { step :other_name, BaseWizardSpecOtherName }
      }.to raise_error(ArgumentError, "Step :other_name reuses name from step :first. Attribute names must be unique across steps.")
    end

    it "raises when a step uses a step id that BaseWizard adds itself" do
      %i[check_answers exit].each do |step_id|
        expect {
          Class.new(BaseWizardSpecWizard) { step step_id, BaseWizardSpecFirst }
        }.to raise_error(ArgumentError, "Step :#{step_id} uses a step id that BaseWizard adds itself.")
      end
    end

    it "raises when a step uses an attribute name of the completed marker" do
      stub_const("BaseWizardSpecCompleted", Class.new do
        include DfE::Wizard::Step

        attribute :completed, :boolean
      end)

      expect {
        Class.new(BaseWizardSpecWizard) { step :confirm, BaseWizardSpecCompleted }
      }.to raise_error(ArgumentError, "Step :confirm uses completed, which the completed marker uses.")
    end
  end

  describe ".commit_with" do
    it "must be called before the wizard is used" do
      stub_const("BaseWizardSpecNoCommit", Class.new(described_class) { step :first, BaseWizardSpecFirst })

      expect {
        build_wizard(:first, wizard_class: BaseWizardSpecNoCommit)
      }.to raise_error(NotImplementedError, "BaseWizardSpecNoCommit must call commit_with")
    end
  end

  describe ".page_step_id" do
    it "finds a form step or check answers from its name in a URL" do
      expect(BaseWizardSpecWizard.page_step_id("second")).to eq(:second)
      expect(BaseWizardSpecWizard.page_step_id("check_answers")).to eq(:check_answers)
    end

    it "finds no step for a name that has no page" do
      expect(BaseWizardSpecWizard.page_step_id("exit")).to be_nil
      expect(BaseWizardSpecWizard.page_step_id("not_a_step")).to be_nil
      expect(BaseWizardSpecWizard.page_step_id(nil)).to be_nil
    end
  end

  describe "the step order" do
    subject(:wizard) { wizard_on(:first) }

    it "starts on the first form step" do
      expect(wizard).to have_root_step(:first)
    end

    it "goes through the form steps, then check answers, then exit" do
      expect(wizard).to have_next_step(:second).from(:first)
      expect(wizard).to have_next_step(:check_answers).from(:second)
      expect(wizard).to have_next_step(:exit).from(:check_answers)
    end

    it "goes back through the form steps" do
      expect(wizard).to have_previous_step(:second).from(:check_answers)
      expect(wizard).to have_previous_step(:first).from(:second)
    end

    it "goes back from the first step to the fallback" do
      expect(wizard.previous_step_path(fallback: "/exit")).to eq("/exit")
    end

    it "has every step valid on check answers once every step is saved" do
      save_every_step

      expect(wizard_on(:check_answers)).to have_flow_path(%i[first second check_answers])
      expect(wizard_on(:check_answers)).to have_valid_path(%i[first second check_answers])
    end

    it "stops the valid path at the first step that is not saved" do
      save(:first, name: "Ada")

      expect(wizard_on(:check_answers)).to have_valid_path(%i[first])
    end
  end

  describe "#answers_expired?" do
    it "is true on a later step when nothing is saved" do
      expect(wizard_on(:second)).to be_answers_expired
      expect(wizard_on(:check_answers)).to be_answers_expired
    end

    it "is false on the first step when nothing is saved, because that is a new journey" do
      expect(wizard_on(:first)).not_to be_answers_expired
    end

    it "is false when an answer is saved" do
      save(:first, name: "Ada")

      expect(wizard_on(:check_answers)).not_to be_answers_expired
    end
  end

  describe "#finish_journey" do
    before do
      save(:first, name: "Ada")
      wizard_on(:check_answers).finish_journey
    end

    it "replaces the answers with the gem's completed marker" do
      expect(BaseWizardSpecWizard.repository_for(state_key:, context:, owner:).read.keys)
        .to contain_exactly(:completed, :completed_at)
    end

    it "makes the journey completed on every step" do
      expect(wizard_on(:first)).to be_completed
      expect(wizard_on(:check_answers)).to be_completed
    end

    it "expires the marker after an hour, not 24 hours" do
      travel(1.hour + 1.second) do
        expect(wizard_on(:check_answers)).not_to be_completed
        expect(wizard_on(:check_answers)).to be_answers_expired
      end
    end
  end

  describe "#completed?" do
    it "is false while the journey has answers" do
      save(:first, name: "Ada")

      expect(wizard_on(:check_answers)).not_to be_completed
    end
  end

  describe "#final_step?" do
    it "is true only on check answers" do
      expect(wizard_on(:second)).not_to be_final_step
      expect(wizard_on(:check_answers)).to be_final_step
    end
  end

  describe "after a Change link" do
    it "continues to check answers when every step is saved" do
      save_every_step

      expect(wizard_on(:first, return_to_review: "first")).to have_next_step(:check_answers)
    end

    it "continues to the next step when a later step is not saved" do
      save(:first, name: "Ada")

      expect(wizard_on(:first, return_to_review: "first")).to have_next_step(:second)
    end

    it "goes back to check answers when every step is valid" do
      save_every_step

      expect(wizard_on(:second, return_to_review: "second")).to have_previous_step(:check_answers)
    end

    it "goes back to the previous step when an earlier step is not valid" do
      save(:second, colour: "blue")

      expect(wizard_on(:second, return_to_review: "second")).to have_previous_step(:first)
    end

    it "goes back to check answers when the edit on this step is not valid" do
      save_every_step

      wizard = wizard_on(:first, return_to_review: "first", first: { name: "" })

      expect(wizard.save_current_step).to be(false)
      expect(wizard).to have_previous_step(:check_answers)
      expect(wizard.back_link_path).to eq("/wizard/#{state_key}/check_answers")
    end

    # A saved answer that is no longer valid, such as an email another user
    # took. Check answers would send the user straight back to this step.
    it "goes back to the previous step when the saved answer on this step is no longer valid" do
      BaseWizardSpecWizard.repository_for(state_key:, context:, owner:).write(name: "Ada", colour: "")

      wizard = wizard_on(:second, return_to_review: "second", show_errors: "true")

      expect(wizard).to have_previous_step(:first)
      expect(wizard.back_link_path).to eq("/wizard/#{state_key}/first")
    end

    it "still goes back to the previous step after another edit on that step fails validation" do
      BaseWizardSpecWizard.repository_for(state_key:, context:, owner:).write(name: "Ada", colour: "")

      wizard = wizard_on(:second, return_to_review: "second", second: { colour: "" })

      expect(wizard.save_current_step).to be(false)
      expect(wizard).to have_previous_step(:first)
    end

    it "shows no Back link when the saved answer on the first step is no longer valid" do
      BaseWizardSpecWizard.repository_for(state_key:, context:, owner:).write(name: "", colour: "blue")

      expect(wizard_on(:first, return_to_review: "first", show_errors: "true").back_link_path).to be_nil
    end
  end

  describe "#back_link_path" do
    it "goes back from the first step to the exit" do
      expect(wizard_on(:first).back_link_path).to eq("/exit")
    end

    it "goes back from a later step to the previous step" do
      save(:first, name: "Ada")

      expect(wizard_on(:second).back_link_path).to eq("/wizard/#{state_key}/first")
    end
  end

  describe "#extract_step_params_from_request" do
    it "ignores a step param that is not a hash, such as ?first=x in a URL" do
      wizard = wizard_on(:first, first: "x")

      expect(wizard.current_step_params).to eq({})
      expect(wizard.current_step.name).to be_nil
    end
  end

  describe "#save_current_step" do
    it "keeps answers for the next request" do
      save(:first, name: "Ada")

      expect(wizard_on(:second).step(:first).name).to eq("Ada")
    end

    it "does not save an answer that is not valid" do
      expect(wizard_on(:first, first: { name: "" }).save_current_step).to be(false)
    end

    it "runs the commit operation on check answers, which posts no step params" do
      save_every_step
      wizard = wizard_on(:check_answers)

      expect(wizard.save_current_step).to be(true)
      expect(wizard.committed).to be(true)
    end

    it "does not run the commit operation when a step is not answered" do
      save(:first, name: "Ada")
      wizard = wizard_on(:check_answers)

      expect(wizard.save_current_step).to be(false)
      expect(wizard.committed).to be_nil
      expect(wizard.current_step.errors.messages).to eq(second: ["can't be blank"])
    end
  end

  describe "#invalid_steps" do
    it "lists the form steps that are not answered, in step order" do
      expect(wizard_on(:check_answers).invalid_steps.map(&:step_id)).to eq(%i[first second])
    end

    it "is empty when every step is answered" do
      save_every_step

      expect(wizard_on(:check_answers).invalid_steps).to be_empty
    end
  end

  describe "#invalid_step_path" do
    it "is the path of the step" do
      expect(wizard_on(:check_answers).invalid_step_path(:second)).to eq("/wizard/#{state_key}/second")
    end

    it "returns to check answers and shows the errors, with show_errors" do
      expect(wizard_on(:check_answers).invalid_step_path(:second, show_errors: true))
        .to eq("/wizard/#{state_key}/second?return_to_review=second&show_errors=true")
    end
  end

  # The gem method that tells a stale answer from a step never answered.
  describe "#step_data_exists?" do
    it "is true when the step has a saved answer, even one that is no longer valid" do
      BaseWizardSpecWizard.repository_for(state_key:, context:, owner:).write(name: "Ada", colour: "")

      expect(wizard_on(:check_answers).step_data_exists?(:second)).to be(true)
    end

    it "is false when the step was never answered" do
      save(:first, name: "Ada")

      expect(wizard_on(:check_answers).step_data_exists?(:second)).to be(false)
    end
  end

  describe "#step_id_from_errors" do
    it "is the first step that is not valid after a failed check answers submit, without validating again" do
      save(:first, name: "Ada")
      wizard = wizard_on(:check_answers)
      expect(wizard.save_current_step).to be(false)

      allow(wizard).to receive(:invalid_steps).and_call_original

      expect(wizard.step_id_from_errors).to eq(:second)
      expect(wizard).not_to have_received(:invalid_steps)
    end

    it "is nil when the commit fails, because commit errors are on :base" do
      stub_const("BaseWizardSpecFailingCommit", Class.new do
        def initialize(repository:, step:) # rubocop:disable Lint/UnusedMethodArgument
          @step = step
        end

        def execute
          @step.errors.add(:base, "Could not save")
          { success: false }
        end
      end)
      stub_const("BaseWizardSpecFailingWizard", Class.new(BaseWizardSpecWizard) { commit_with BaseWizardSpecFailingCommit })
      BaseWizardSpecFailingWizard.repository_for(state_key:, context:, owner:).write(name: "Ada", colour: "blue")

      wizard = build_wizard(:check_answers, wizard_class: BaseWizardSpecFailingWizard)

      expect(wizard.save_current_step).to be(false)
      expect(wizard.step_id_from_errors).to be_nil
    end

    it "is nil on a form step" do
      wizard = wizard_on(:first, first: { name: "" })
      expect(wizard.save_current_step).to be(false)

      expect(wizard.step_id_from_errors).to be_nil
    end
  end

  describe "#exit_path" do
    it "is the path the subclass builds" do
      expect(wizard_on(:first).exit_path).to eq("/exit")
    end
  end

  describe ".repository_for" do
    it "keys answers by wizard class, context, owner and state key" do
      repository = BaseWizardSpecWizard.repository_for(state_key:, context:, owner:)

      expect(repository.cache_key).to eq("BaseWizardSpecWizard:year=2027:owner=user-1:state_key=spec-state-key")
    end

    it "gives different keys to classes whose names underscore to the same text" do
      stub_const("BaseWizardSpec::AddWizard", Class.new(BaseWizardSpecWizard))
      stub_const("BaseWizardSpecAddWizard", Class.new(BaseWizardSpecWizard))

      keys = [BaseWizardSpec::AddWizard, BaseWizardSpecAddWizard].map do |wizard_class|
        wizard_class.repository_for(state_key:, context:, owner:).cache_key
      end

      expect(keys.uniq.size).to eq(2)
    end

    it "gives the same key whatever order the context is in" do
      one = BaseWizardSpecWizard.repository_for(state_key:, context: { year: "2027", code: "A1" }, owner:)
      other = BaseWizardSpecWizard.repository_for(state_key:, context: { code: "A1", year: "2027" }, owner:)

      expect(one.cache_key).to eq(other.cache_key)
      expect(one.cache_key).to eq("BaseWizardSpecWizard:code=A1:year=2027:owner=user-1:state_key=spec-state-key")
    end

    it "gives different keys to contexts whose values join to the same text" do
      keys = [
        { code: "A1_2027" },
        { code: "A1", year: "2027" },
        { code: "A1:year=2027" },
      ].map { |context| BaseWizardSpecWizard.repository_for(state_key:, context:, owner:).cache_key }

      expect(keys.uniq.size).to eq(3)
    end

    it "raises when the owner is blank, because every user would share the key" do
      [nil, ""].each do |blank|
        expect {
          BaseWizardSpecWizard.repository_for(state_key:, context:, owner: blank)
        }.to raise_error(ArgumentError, "BaseWizardSpecWizard needs an owner for the cache key")
      end
    end

    it "keeps journeys with different owners apart" do
      save(:first, name: "Ada")

      other = build_wizard(:second, owner: "user-2")

      expect(other.step(:first).name).to be_nil
      expect(other).to be_answers_expired
    end

    it "keeps journeys with different state keys apart" do
      save(:first, name: "Ada")

      other = build_wizard(:second, state_key: "other")

      expect(other.step(:first).name).to be_nil
    end
  end
end
