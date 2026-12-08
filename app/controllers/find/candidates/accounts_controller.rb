# frozen_string_literal: true

module Find
  module Candidates
    class AccountsController < ApplicationController
      before_action :require_authentication

      def show; end

      def delete; end

      def destroy
        email_address = @candidate.email_address
        id_token = Current.session.id_token

        deleted = ::Candidates::DeleteService.call(candidate: @candidate, retention: true)
        CandidateMailer.account_deleted(email_address).deliver_later if deleted

        reset_candidate_session

        flash[:success_with_body] = {
          "title" => t(".success_title"),
          "body" => [t(".success_body"), t(".one_login_body_html", one_login_link:)],
        }
        redirect_to after_sign_out_url(id_token), allow_other_host: true
      end

    private

      def one_login_link
        helpers.govuk_link_to(t(".one_login_link"), Settings.one_login.profile_url, class: "govuk-notification-banner__link")
      end
    end
  end
end
