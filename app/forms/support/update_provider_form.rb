# frozen_string_literal: true

module Support
  class UpdateProviderForm
    delegate :valid?, to: :provider

    def initialize(provider, attributes:)
      @provider = provider
      @attributes = attributes
      assign_attributes
    end

    def save
      return false unless provider.valid?

      provider.save!
      true
    end

    def provider_code_updated?
      provider.saved_change_to_provider_code?
    end

    def submitted_provider_code
      return unless provider_code_submitted?

      attribute_value(:provider_code).to_s
    end

  private

    attr_reader :provider, :attributes

    def assign_attributes
      @provider.assign_attributes(attributes)
      remove_accredited_provider_number
    end

    def remove_accredited_provider_number
      return unless @provider.accredited_changed?(to: false)

      @provider.accredited_provider_number = nil
    end

    def provider_code_submitted?
      attributes.key?(:provider_code) || attributes.key?("provider_code")
    end

    def attribute_value(name)
      attributes[name].nil? ? attributes[name.to_s] : attributes[name]
    end
  end
end
