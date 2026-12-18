# frozen_string_literal: true

class RemoveApplicationsOpenFromFromCourse < ActiveRecord::Migration[8.1]
  def change
    safety_assured { remove_column :course, :applications_open_from, :date }
  end
end
