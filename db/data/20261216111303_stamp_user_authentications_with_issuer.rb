# frozen_string_literal: true

class StampUserAuthenticationsWithIssuer < ActiveRecord::Migration[8.1]
  def up
    return unless Rails.env.production?

    issuer = Authentications::DfESignInOmniAuth.new.issuer
    user_links = Authentication.where(authenticable_type: "User", provider: :dfe_signin)
    shared_subjects = user_links.group(:subject_key).having("COUNT(DISTINCT authenticable_id) > 1").select(:subject_key)

    user_links.where(subject_key: shared_subjects).delete_all
    user_links.where(issuer: nil).where(authenticable_id: user_links.where(issuer:).select(:authenticable_id)).delete_all
    user_links.where(issuer: nil).update_all(issuer:)
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
