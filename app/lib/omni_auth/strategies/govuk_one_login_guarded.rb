module OmniAuth
  module Strategies
    # The gem raises NoMethodError on a callback whose session has no oidc data
    # (expired or dropped cookie). Fail with a known key before the gem runs.
    class GovukOneLoginGuarded < OmniAuth::Strategies::GovukOneLogin
      def callback_phase
        return fail!(:session_expired) if session[:oidc].blank?

        super
      end
    end
  end
end
