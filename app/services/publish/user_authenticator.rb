# frozen_string_literal: true

module Publish
  class UserAuthenticator
    attr_reader :oauth

    def initialize(oauth:)
      @oauth = oauth
    end

    # @return User or nil
    def call
      return if oauth.uid.blank?

      user = if FeatureFlag.active?(:dfe_sign_in_subject_lookup)
               linked_user || user_linked_by_email
             else
               user_by_email_recording_link
             end
      return unless user

      update_user_details(user)
      user
    end

  private

    def linked_user
      User.joins(:authentications).find_by(authentication: { provider:, issuer:, subject_key: oauth.uid })
    end

    def user_linked_by_email
      return unless (user = user_by_email)
      return user if link_by_email(user)

      log_refuse_second_subject_for(user)
    end

    def user_by_email_recording_link
      subject_holder = linked_user
      unless (user = user_by_email)
        log_subject_would_sign_in_without_email_match(subject_holder) if subject_holder
        return
      end

      if subject_holder && subject_holder != user
        log_subject_would_sign_in_instead_of(user, subject_holder)
      elsif subject_holder.nil? && !link_by_email(user)
        log_second_subject_would_be_refused_for(user)
      end
      user
    end

    def log_refuse_second_subject_for(user)
      Rails.logger.warn("[UserAuthenticator] refused sign-in for user #{user.id}: email matches but a different subject is linked for this issuer")
      nil
    end

    def log_subject_would_sign_in_without_email_match(subject_holder)
      Rails.logger.warn("[UserAuthenticator] shadow: would sign in user #{subject_holder.id} by subject; no user has this email")
    end

    def log_subject_would_sign_in_instead_of(user, subject_holder)
      Rails.logger.warn("[UserAuthenticator] shadow: would sign in user #{subject_holder.id} by subject instead of user #{user.id} by email")
    end

    def log_second_subject_would_be_refused_for(user)
      Rails.logger.warn("[UserAuthenticator] shadow: would refuse sign-in for user #{user.id}: a different subject is linked for this issuer")
    end

    def link_by_email(user)
      user.with_lock do
        link = user.authentications.find_by(provider:, issuer:)
        next link.subject_key == oauth.uid if link

        user.authentications.create!(provider:, issuer:, subject_key: oauth.uid)
      end
    end

    def user_by_email
      User.find_by(email: email_address)
    end

    def update_user_details(user)
      attributes = { last_login_date_utc: Time.zone.now }
      attributes[:first_name] = oauth.info.first_name if oauth.info.first_name.present?
      attributes[:last_name] = oauth.info.last_name if oauth.info.last_name.present?

      user.update!(attributes)
    end

    def provider
      ::Authentication.provider_map(oauth.provider)
    end

    def issuer
      Authentications::DfESignInOmniAuth.new.issuer
    end

    def email_address
      oauth.info.email&.downcase
    end
  end
end
