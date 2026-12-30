module Find
  module Authentication
    extend ActiveSupport::Concern

    RETURN_TO_AFTER_AUTHENTICATING_SESSION_KEY = "return_to_after_authenticating".freeze
    # This intent is stored in the anonymous Rails cookie session before a
    # database-backed candidate Session exists, so it needs its own expiry.
    RETURN_TO_AFTER_AUTHENTICATING_MAX_AGE = 30.minutes
    RETURN_TO_AFTER_AUTHENTICATING_MAX_BYTES = 2.kilobytes

    included do
      before_action :load_session
      helper_method :authenticated?
      helper_method :candidate_session
    end

  private

    # Manage session
    #
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def load_session
      resume_session
    end

    def find_session_by_cookie
      return unless candidate_session

      db_session = Session.find_by(session_key: candidate_session, sessionable_type: "Candidate")
      return unless db_session

      unless db_session.active?
        db_session.destroy!
        reset_candidate_session
        return
      end

      db_session.touch
      db_session
    end

    def omniauth
      request.env["omniauth.auth"]
    end

    # Create session
    #
    def start_new_session_for(user, oauth)
      ::Authentication.transaction do
        next unless Candidate.lock_for_sign_in(user.id)

        terminate_session
        user.sessions.destroy_all
        user.update_columns(last_signed_in_at: Time.current, inactivity_email_sent_at: nil)

        user.sessions.create!(session_key: candidate_session, id_token: oauth.credentials.id_token, user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
          Current.session = session
        end
      end
    end

    def request_authentication
      store_return_to_after_authenticating

      respond_to do |format|
        format.html do
          flash[:sign_in] = "You must sign in to visit that page."
          flash[:sign_in_reason] = reason_for_request
          redirect_to find_root_path
        end

        format.json do
          redirect_path = find_root_path
          if reason_for_request_from_json == :save_course && params[:course_id].present?
            redirect_path = sign_in_find_candidate_saved_courses_path(course_id: params[:course_id])
          end

          render json: { redirect: redirect_path }, status: :unauthorized
        end
      end
    end

    def return_to_after_authenticating
      stored_value = session.delete(RETURN_TO_AFTER_AUTHENTICATING_SESSION_KEY)
      path = return_to_path_from(stored_value)

      url_from(path)
    end

    def reason_for_request
      :general
    end

    def reason_for_request_from_json
      if request.path.start_with?("/candidate/saved-courses")
        :save_course
      else
        :general
      end
    end

    def store_return_to_after_authenticating
      path = request.fullpath
      path = request.path if path.bytesize > RETURN_TO_AFTER_AUTHENTICATING_MAX_BYTES

      session[RETURN_TO_AFTER_AUTHENTICATING_SESSION_KEY] = {
        "path" => path,
        "stored_at" => Time.current.to_i,
      }
    end

    def return_to_path_from(stored_value)
      return stored_value if stored_value.is_a?(String)
      return unless stored_value.is_a?(Hash)

      stored_value = stored_value.with_indifferent_access
      return unless return_to_after_authenticating_fresh?(stored_value[:stored_at])

      stored_value[:path]
    end

    def return_to_after_authenticating_fresh?(stored_at)
      return false if stored_at.blank?

      stored_at.to_i >= RETURN_TO_AFTER_AUTHENTICATING_MAX_AGE.ago.to_i
    end

    # Destroy session
    #
    def terminate_session
      Current.session&.destroy!
      reset_candidate_session
    end

    def after_sign_out_url(id_token)
      return find_root_path unless Settings.one_login.enabled && id_token

      OmniAuth::GovukOneLogin::LogoutUtility
        .new(end_session_endpoint: Settings.one_login.logout_url)
        .build_request(id_token_hint: id_token, post_logout_redirect_uri: Settings.one_login.post_logout_url)
        .redirect_uri
    end

    # Cookie management
    #
    def candidate_session
      cookies.signed[cookie_name] ||= new_cookie
      cookies.signed[cookie_name]
    end

    def reset_candidate_session
      cookies.signed[cookie_name] = new_cookie
    end

    def new_cookie
      {
        value: SecureRandom.hex(32),
        httponly: true,
        same_site: :lax,
        secure: !Rails.env.in?(%(development test)),
      }
    end

    def cookie_name
      Settings.cookies.candidate_session.name
    end
  end
end
