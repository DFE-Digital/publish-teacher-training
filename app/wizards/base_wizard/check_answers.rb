# frozen_string_literal: true

class BaseWizard
  class CheckAnswers
    include DfE::Wizard::Step

    validate :every_step_answered

    def self.permitted_params
      []
    end

  private

    # Each step that is not answered gets the full message of its first
    # error, keyed by the step so the error summary can link to its row.
    # The full message names the field, because check answers shows no
    # field next to it.
    def every_step_answered
      wizard.invalid_steps.each do |step|
        errors.add(step.step_id, step.errors.first.full_message)
      end
    end
  end
end
