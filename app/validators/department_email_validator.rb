# frozen_string_literal: true

class DepartmentEmailValidator < ActiveModel::EachValidator
  DEPARTMENT_EMAIL = /\A[^@\s]+@(digital\.)?education\.gov\.uk\z/

  def validate_each(record, attribute, value)
    record.errors.add(attribute, options[:message] || :not_department) unless DEPARTMENT_EMAIL.match?(value.to_s)
  end
end
