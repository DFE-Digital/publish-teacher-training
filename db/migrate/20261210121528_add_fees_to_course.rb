# frozen_string_literal: true

class AddFeesToCourse < ActiveRecord::Migration[8.1]
  def change
    add_column :course, :fee_uk_eu, :integer # rubocop:disable Rails/BulkChangeTable
    add_column :course, :fee_international, :integer
    add_column :course, :fee_schedule, :text
    add_column :course, :additional_fees, :text
    add_column :course, :financial_support, :text
    add_column :course, :fee_details, :text
  end
end
