# frozen_string_literal: true

class AddIssuerToAuthentication < ActiveRecord::Migration[8.1]
  def change
    add_column :authentication, :issuer, :string
  end
end
