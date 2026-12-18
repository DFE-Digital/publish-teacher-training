# frozen_string_literal: true

require "rails_helper"

describe DepartmentEmailValidator do
  subject(:instance) { model.new(email:) }

  let(:model) do
    Class.new do
      include ActiveModel::Model

      attr_accessor :email

      validates :email, department_email: true

      def self.name = "DepartmentEmailModel"
    end
  end

  shared_examples "a Department email" do |value|
    let(:email) { value }

    it { is_expected.to be_valid }
  end

  shared_examples "an email outside the Department" do |value|
    let(:email) { value }

    it "is not valid" do
      expect(instance).not_to be_valid
      expect(instance.errors).to be_of_kind(:email, :not_department)
    end
  end

  it_behaves_like "a Department email", "luke@education.gov.uk"
  it_behaves_like "a Department email", "luke@digital.education.gov.uk"

  it_behaves_like "an email outside the Department", nil
  it_behaves_like "an email outside the Department", "luke@jedi.com"
  it_behaves_like "an email outside the Department", "luke@education.gov.uk.example.com"
  it_behaves_like "an email outside the Department", "luke@other.education.gov.uk"
  it_behaves_like "an email outside the Department", "luke@jedi.com@education.gov.uk"
  it_behaves_like "an email outside the Department", "@education.gov.uk"

  context "with a message option" do
    let(:model) do
      Class.new do
        include ActiveModel::Model

        attr_accessor :email

        validates :email, department_email: { message: "must be a Department email" }

        def self.name = "DepartmentEmailModel"
      end
    end

    let(:email) { "luke@jedi.com" }

    it "uses the message" do
      expect(instance).not_to be_valid
      expect(instance.errors[:email]).to include("must be a Department email")
    end
  end
end
