# frozen_string_literal: true

class AddInactivityColumnsToCandidate < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :candidate, :last_signed_in_at, :datetime # rubocop:disable Rails/BulkChangeTable
    add_column :candidate, :inactivity_email_sent_at, :datetime
    add_index :candidate, :last_signed_in_at, algorithm: :concurrently
  end
end
