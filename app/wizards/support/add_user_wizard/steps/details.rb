# frozen_string_literal: true

class Support::AddUserWizard
  module Steps
    class Details
      include DfE::Wizard::Step
      include ActiveModel::Validations::Callbacks

      DEPARTMENT_EMAIL = /\A.*@(digital\.)?education\.gov\.uk\z/

      attribute :first_name, :string
      attribute :last_name, :string
      attribute :email, :string
      attribute :admin, :boolean, default: false

      before_validation :normalise_email

      validates :first_name, presence: true
      validates :last_name, presence: true
      validates :email, presence: true
      validates :email, email_address: true, allow_blank: true
      validates :email, format: { with: DEPARTMENT_EMAIL, message: :not_department }, if: :admin, allow_blank: true
      validate :email_taken

      def self.permitted_params
        %i[first_name last_name email admin]
      end

    private

      def normalise_email
        self.email = email.to_s.strip.downcase
      end

      def email_taken
        return if email.blank?

        errors.add(:email, :taken) if User.exists?(email:)
      end
    end
  end
end
