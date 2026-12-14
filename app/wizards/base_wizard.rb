# frozen_string_literal: true

# A wizard with one or more form steps in a fixed order, a check answers
# page, and a commit. For branching journeys, use DfE::Wizard directly.
# See guides/base-wizard.md.
#
# Answers are kept in Rails.cache under a key built from the wizard class,
# the context values, the owner and a per-journey state_key. Attribute names must be
# unique across steps, because the gem stores all answers in one hash.
# step raises if they are not.
#
#   class Support::AddUserWizard < BaseWizard
#     step :details, Steps::Details
#     commit_with Operations::CreateUser
#
#     def build_step_path(helpers, step_id, **options)
#       helpers.wizard_support_recruitment_cycle_users_path(
#         context[:recruitment_cycle_year], state_key:, step: step_id, **options
#       )
#     end
#
#     def build_exit_path(helpers)
#       helpers.support_recruitment_cycle_users_path(context[:recruitment_cycle_year])
#     end
#   end
class BaseWizard
  include DfE::Wizard

  CACHE_EXPIRY = 24.hours
  COMPLETED_EXPIRY = 1.hour
  RESERVED_STEP_IDS = %i[check_answers exit].freeze
  # The gem's completed marker keys. finish_journey saves them beside the
  # answers, and the gem reads a key that matches a step attribute as an
  # answer, so completed? would never be true.
  RESERVED_ATTRIBUTE_NAMES = %w[completed completed_at].freeze

  class_attribute :form_steps, default: {}
  class_attribute :commit_operation

  class << self
    # Raises if the step uses an id that BaseWizard adds itself, uses an
    # attribute name of the completed marker, or reuses an attribute name
    # from another step, because the gem stores all answers in one hash and
    # one would overwrite the other.
    def step(step_id, step_class)
      if RESERVED_STEP_IDS.include?(step_id)
        raise ArgumentError, "Step :#{step_id} uses a step id that BaseWizard adds itself."
      end

      reserved = step_class.attribute_names & RESERVED_ATTRIBUTE_NAMES
      if reserved.any?
        raise ArgumentError, "Step :#{step_id} uses #{reserved.join(', ')}, which the completed marker uses."
      end

      form_steps.except(step_id).each do |other_step_id, other_step_class|
        shared = step_class.attribute_names & other_step_class.attribute_names
        next if shared.empty?

        raise ArgumentError, "Step :#{step_id} reuses #{shared.join(', ')} from step :#{other_step_id}. " \
                             "Attribute names must be unique across steps."
      end

      self.form_steps = form_steps.merge(step_id => step_class)
    end

    def first_step_id
      form_steps.keys.first
    end

    # The steps that have a page: the form steps and check answers.
    def page_step_ids
      [*form_steps.keys, :check_answers]
    end

    # The step that has a page with this name in the URL, or nil. The name
    # is compared as a string, so a name from a URL is not made into a symbol.
    def page_step_id(name)
      page_step_ids.find { |step_id| step_id.to_s == name.to_s }
    end

    def commit_with(operation)
      self.commit_operation = operation
    end

    # A new journey, positioned on the first step.
    def start(context:, owner:)
      new(state_key: SecureRandom.uuid, context:, owner:)
    end

    def repository_for(state_key:, context:, owner:, expires_in: CACHE_EXPIRY)
      DfE::Wizard::Repository::Cache.new(
        cache: Rails.cache,
        key: cache_key_for(state_key:, context:, owner:),
        expires_in:,
      )
    end

    # The class name is used as it is, so two classes cannot share a key.
    # Each context value is named and escaped, so two different contexts
    # cannot give the same key. The context is sorted by key, so the order
    # it is built in does not matter. The owner, usually the current user,
    # is always in the key, so a copied URL finds no answers for another
    # user. A blank owner raises, because every user would share the key.
    def cache_key_for(state_key:, context:, owner:)
      raise ArgumentError, "#{name} needs an owner for the cache key" if owner.blank?

      parts = context.sort_by { |key, _| key.to_s }.map { |key, value| "#{key}=#{CGI.escape(value.to_s)}" }

      [name, *parts, "owner=#{CGI.escape(owner.to_s)}", "state_key=#{CGI.escape(state_key.to_s)}"].join(":")
    end
  end

  attr_reader :state_key, :context, :owner

  def initialize(state_key:, owner:, context: {}, **)
    super(state_store: StateStore.new(repository: self.class.repository_for(state_key:, context:, owner:)), **)
    raise NotImplementedError, "#{self.class} must call commit_with" if commit_operation.nil?

    @state_key = state_key
    @context = context
    @owner = owner
  end

  def steps_processor
    @steps_processor ||= DfE::Wizard::StepsProcessor::Graph.draw(self, predicate_caller: state_store) do |graph|
      graph.root self.class.first_step_id

      form_steps.each { |step_id, step_class| graph.add_node step_id, step_class }
      graph.add_node :check_answers, CheckAnswers
      graph.add_node :exit, DfE::Wizard::Core::Redirect

      [*self.class.page_step_ids, :exit].each_cons(2) do |from, to|
        graph.add_edge from:, to:
      end

      graph.before_next_step(:handle_return_to_review)
      graph.before_previous_step(:handle_back_to_review)
    end
  end

  def steps_operator
    @steps_operator ||= DfE::Wizard::StepsOperator::Builder.draw(wizard: self, callable: state_store) do |builder|
      builder.on_step(:check_answers, use: [DfE::Wizard::Operations::Validate, commit_operation])
    end
  end

  def route_strategy
    @route_strategy ||= DfE::Wizard::RouteStrategy::DynamicRoutes.new(
      state_store:,
      path_builder: lambda { |step_id, _state_store, helpers, options|
        step_id == :exit ? build_exit_path(helpers) : build_step_path(helpers, step_id, **options.compact)
      },
    )
  end

  # Subclasses return the path for a wizard step.
  def build_step_path(_helpers, _step_id, **_options)
    raise NotImplementedError, "#{self.class} must implement #build_step_path"
  end

  # Subclasses return where to go when the journey ends or is cancelled.
  def build_exit_path(_helpers)
    raise NotImplementedError, "#{self.class} must implement #build_exit_path"
  end

  def exit_path
    resolve_step_path(:exit)
  end

  # The Back link, or nil when the page shows none. Back from the first
  # step goes to the exit, except after a Change link when the saved answer
  # on the first step is no longer valid. Back cannot return to check
  # answers then, and the user did not ask to leave the journey, so the
  # page shows no Back link and Cancel is the way out. On the first step,
  # handle_back_to_review gives no step only in that case, because no step
  # comes before it.
  def back_link_path
    previous_step_path || (exit_path if return_to_review_param.blank?)
  end

  # The form steps that are not answered, or whose answers are no longer
  # valid, in step order.
  def invalid_steps
    form_steps.keys.filter_map { |step_id| step(step_id) unless valid?(step_id) }
  end

  # The path of a step that is not valid. With show_errors, the step shows
  # its errors, and Continue and Back return to check answers.
  def invalid_step_path(step_id, show_errors: false)
    return resolve_step_path(step_id) unless show_errors

    resolve_step_path(step_id, return_to_review: step_id, show_errors: true)
  end

  # After a failed check answers submit, the first step whose answer is not
  # valid. It is read from the check answers errors, which are keyed by step
  # id in step order, so the steps are not validated again. Nil when the
  # commit failed instead, because commit operations put their errors on
  # :base.
  def step_id_from_errors
    return unless final_step?

    step_id = current_step.errors.attribute_names.first
    step_id if form_steps.key?(step_id)
  end

  # Replaces the answers with the gem's completed marker, so the gem's
  # completed? is true. The gem's mark_completed keeps the answers, and
  # its repository has one fixed expiry, so this writes the marker through
  # a repository that expires after COMPLETED_EXPIRY. Back and a second
  # submit then find a finished journey, not expired answers.
  def finish_journey
    self.class.repository_for(state_key:, context:, owner:, expires_in: COMPLETED_EXPIRY)
      .save(completed: true, completed_at: Time.current)
  end

  # True on any step after the first when nothing is saved for this
  # journey. The first step with nothing saved is a new journey.
  def answers_expired?
    current_step_name != self.class.first_step_id && state_store.repository.read.blank?
  end

  def final_step?
    current_step_name == :check_answers
  end

  # After a Change link, Continue returns to check answers instead of the
  # next step, once every step before check answers is saved.
  def handle_return_to_review
    return if return_to_review_param.blank?

    handle_return_to_check_your_answers(:check_answers)
  end

  # After a Change link, Back returns to check answers, once every step
  # before this one is valid and the saved answer on this step is valid.
  # Otherwise Back goes to the previous step. The saved answer is checked,
  # not the answer just posted, so Back still returns to check answers
  # after an edit on this step fails validation. A saved answer that is no
  # longer valid, such as an email another user took, would make check
  # answers send the user straight back here.
  def handle_back_to_review
    return if return_to_review_param.blank?
    return unless valid_path_to?(current_step_name)
    return unless saved_answer_valid?(current_step_name)

    handle_back_in_check_your_answers(:check_answers, return_to_review_param)
  end

  # The gem's valid? adds the posted params to the current step, so this
  # builds the step from the saved answers only.
  def saved_answer_valid?(step_id)
    step_class = form_steps[step_id]
    return true if step_class.nil?

    step_class.new(**raw_step_data(step_id).symbolize_keys, wizard: self, step_id:).valid?
  end

  # Change links put return_to_review on the query string. The wizard's filtered
  # step params do not include it, so this reads the raw request params.
  def return_to_review_param
    @current_step_params[:return_to_review]
  end

  # A GET, or the check answers form, posts no step params. The gem would
  # rescue the missing key and log it; this returns {} without the log.
  # A step param that is not a hash, such as ?first=x in a URL, also gives
  # {}, because the gem would call permit on a String and raise.
  def extract_step_params_from_request
    step_params = @current_step_params[current_step_name]
    return {} unless step_params.present? && (step_params.is_a?(ActionController::Parameters) || step_params.is_a?(Hash))

    super
  end
end
