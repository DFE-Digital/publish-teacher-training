# frozen_string_literal: true

class AddUniqueUserSubjectIndexToAuthentication < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :authentication, %i[issuer subject_key], unique: true, where: "authenticable_type = 'User'", algorithm: :concurrently
  end
end
