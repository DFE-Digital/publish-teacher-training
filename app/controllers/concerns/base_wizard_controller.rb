# frozen_string_literal: true

# Controller actions for a BaseWizard.
#
# Including controllers define:
#   authorize_wizard       - the access check, run before the wizard is built
#   wizard_class           - the BaseWizard subclass
#   wizard_context         - a hash of route params that scope the journey
#   wizard_success_message - the flash shown after the commit
#
# They can override:
#   wizard_completed_path  - defaults to the exit path
#   wizard_owner           - who the answers belong to, part of the cache
#                            key; defaults to the current user's id
#
# Step partials live in "<controller_path>/steps/_<step_id>.html.erb".
module BaseWizardController
  extend ActiveSupport::Concern

  included do
    before_action :authorize_wizard
    before_action :set_wizard, except: :new
    before_action :exit_expired_journey, except: :new
    before_action :redirect_to_first_invalid_step, only: :show

    helper_method :wizard, :current_step, :current_step_name
  end

  def new
    redirect_to wizard_class.start(context: wizard_context, owner: wizard_owner).current_step_path
  end

  # After a failed check answers submit, the step opens with show_errors,
  # so its errors show next to its fields.
  def show
    current_step.valid? if params[:show_errors].present?
    render "base_wizards/show"
  end

  # A check answers submit with an answer that is no longer valid goes to
  # the step of that answer, to fix it there. Continue then returns to
  # check answers. Any other failure shows the page again with its errors.
  def update
    if wizard.save_current_step
      return complete if wizard.final_step?

      redirect_to wizard.next_step_path
    elsif (step_id = wizard.step_id_from_errors)
      redirect_to wizard.invalid_step_path(step_id, show_errors: true)
    else
      render "base_wizards/show", status: :unprocessable_content
    end
  end

private

  attr_reader :wizard

  # Runs before the wizard is built, on every action, so a user who fails
  # the check never reads the answers or runs the step validations. Each
  # controller must define it. A controller whose parent already checks
  # access, such as Support, defines it with an empty body on purpose.
  def authorize_wizard
    raise NotImplementedError, "#{self.class} must implement #authorize_wizard"
  end

  delegate :current_step, :current_step_name, to: :wizard, private: true

  # The completed path and the success message are built before the answers
  # are replaced with the completed marker, so an override of either can
  # read the answers.
  def complete
    completed_path = wizard_completed_path
    flash[:success] = wizard_success_message
    wizard.mark_completed
    redirect_to completed_path
  end

  def wizard_completed_path
    wizard.exit_path
  end

  # Kept out of wizard_context, because subclasses build paths from the
  # context.
  def wizard_owner
    current_user.id
  end

  # A step with no page, such as a mistyped step or :exit, is not found.
  def set_wizard
    step_id = wizard_class.page_step_id(params[:step])
    return render_not_found if step_id.nil?

    @wizard = wizard_class.new(
      state_key: params[:state_key],
      context: wizard_context,
      owner: wizard_owner,
      current_step: step_id,
      current_step_params: params,
    )
  end

  # A finished journey, opened again with Back, goes to the exit page with
  # no message. A journey whose answers are gone, because they expired or
  # the state_key is not known, goes to the exit page with a message to
  # start again.
  def exit_expired_journey
    return redirect_to wizard.exit_path if wizard.completed?
    return unless wizard.answers_expired?

    flash[:warning] = t("base_wizard.answers_expired")
    redirect_to wizard.exit_path
  end

  # A step opens only when every step before it is valid. A journey that
  # skips a step, or whose answers expired, goes back to the first step
  # that is not valid. On check answers, a step whose saved answer is no
  # longer valid opens with its errors shown, and Continue returns to
  # check answers. This runs on show only, because update on check answers
  # sends the user to the step with its errors shown. The invalid steps are
  # worked out once, because each one runs the step validations again.
  def redirect_to_first_invalid_step
    return if wizard.valid_path_to_current_step?

    step_id = wizard.invalid_steps.first.step_id
    show_errors = wizard.final_step? && wizard.answered?(step_id)
    redirect_to wizard.invalid_step_path(step_id, show_errors:)
  end
end
