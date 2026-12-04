# frozen_string_literal: true

class BaseWizard
  class CheckAnswers
    include DfE::Wizard::Step

    validate :every_step_answered

    def self.permitted_params
      []
    end

  private

    # Stops the commit while a step is not answered. The controller then
    # sends the user to that step, where its errors show next to its fields.
    def every_step_answered
      wizard.invalid_steps.each do |step|
        errors.add(step.step_id, step.errors.first.message)
      end
    end
  end
end
