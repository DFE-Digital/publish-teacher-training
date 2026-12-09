# frozen_string_literal: true

class ProviderCodeValidator < ActiveModel::EachValidator
  FORMAT = /\A(?=[A-Z0-9]{3}\z)(?=.*\d)[A-Z0-9]{3}\z/

  def validate_each(record, attribute, value)
    code = value.to_s

    if code.length != 3
      record.errors.add(attribute, :wrong_length, count: 3)
      return
    end

    record.errors.add(attribute, :invalid) unless code.match?(FORMAT)
  end
end
