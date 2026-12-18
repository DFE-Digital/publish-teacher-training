# frozen_string_literal: true

class CreateRecruitmentCycleEmail < ActiveRecord::Migration[8.1]
  def change
    create_table :recruitment_cycle_email do |t|
      t.references :user, null: false, foreign_key: { to_table: :user, on_delete: :cascade }
      t.references :recruitment_cycle, null: false, foreign_key: { to_table: :recruitment_cycle }, index: false
      t.string :kind, null: false
      t.datetime :sent_at

      t.timestamps
    end

    # Leads with the cycle and kind, so the daily job's lookup of who has had
    # an email uses it too.
    add_index :recruitment_cycle_email,
              %i[recruitment_cycle_id kind user_id],
              unique: true,
              name: "index_recruitment_cycle_email_on_cycle_kind_and_user"
  end
end
