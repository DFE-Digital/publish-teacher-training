# frozen_string_literal: true

class Support::AddUserWizard
  class CheckAnswersPresenter
    include DfE::Wizard::CheckAnswersPresenter

    def details_rows
      rows_for(:details, %i[first_name last_name email admin])
    end

    def format_value(attribute, value)
      return value unless attribute == :admin

      I18n.t(value ? "support.users.checks.show.yes" : "support.users.checks.show.no")
    end

    # "Email address" becomes "email address", for the Change link.
    def visually_hidden_text(row)
      row.label.sub(/\A[A-Z](?=[a-z])/, &:downcase)
    end
  end
end
