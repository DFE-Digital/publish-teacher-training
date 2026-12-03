# frozen_string_literal: true

class CreateProviderHistoryZendeskTicket < ActiveRecord::Migration[8.1]
  def change
    create_table :provider_history_zendesk_ticket do |t|
      t.references :audit, null: false, foreign_key: { to_table: :audit }, index: false
      t.string :change_type, null: false
      t.string :ticket_number, null: false

      t.timestamps
    end

    add_index :provider_history_zendesk_ticket,
              %i[audit_id change_type],
              unique: true,
              name: "index_provider_history_zendesk_ticket_on_audit_and_change_type"
  end
end
