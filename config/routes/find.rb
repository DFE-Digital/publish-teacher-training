# frozen_string_literal: true

namespace :find, path: "/", defaults: { host: URI.parse(Settings.find_url).host } do
  root to: "homepage#index"

  get "track_click", to: "track#track_click"
  get "track_apply_to_course_click", to: "track#track_apply_to_course_click"

  get "/accessibility", to: "pages#accessibility", as: :accessibility
  get "/privacy", to: "pages#privacy", as: :privacy
  get "/terms-conditions", to: "pages#terms", as: :terms
  get "/applications", to: "pages#applications", as: :applications
  get "/course/:provider_code/:course_code/cycle/:cycle_year",
      to: "courses#show",
      as: "course_cycle",
      constraints: { cycle_year: /\d{4}/ }
  get "/course/:provider_code/:course_code", to: "courses#show", as: "course"
  get "/course/:provider_code/:course_code/placements", to: "placements#index", as: :placements
  get "/course/:provider_code/:course_code/apply", to: "courses#apply", as: :apply
  get "/course/:provider_code/:course_code/git/:git_path", to: "courses#git_redirect", as: :get_into_teaching_redirect
  get "/course/:provider_code/:course_code/provider/website", to: "courses#provider_website", as: :provider_website
  get "/course/:provider_code/:course_code/confirm-apply", to: "courses#confirm_apply", as: :confirm_apply
  get "/course/:provider_code/:course_code/school-experience-interstitial", to: "courses#school_experience_interstitial", as: :school_experience_interstitial

  get "/geolocation-suggestions", to: "geolocation_suggestions#index"

  get "/results", to: "results#index", as: "results"
  get "/results/sign-in", to: "results#sign_in", as: "results_sign_in"
  get "/primary", to: "primary_subjects#index"
  post "/primary", to: "primary_subjects#submit"
  get "/secondary", to: "secondary_subjects#index"
  post "/secondary", to: "secondary_subjects#submit"

  get "/cycle-has-ended", to: "pages#cycle_has_ended", as: "cycle_has_ended"

  scope module: :courses, path: "/courses" do
    get "/:provider_code/:course_code/provider", to: "providers#show", as: :provider
    get "/:provider_code/:course_code/accredited-by", to: "accrediting_providers#show", as: :accrediting_provider
    get "/:provider_code/:course_code/training-with-disabilities", to: "training_with_disabilities#show", as: :training_with_disabilities
  end

  constraints ->(_req) { FeatureFlag.candidate_authentication_active? } do
    scope module: "authentication" do
      resource :sessions, path: "auth", only: %i[] do
        get ":provider/callback", action: :callback

        get "/failure", to: "sessions#failure"
        post ":provider/backchannel-logout", to: "sessions#backchannel_logout"
      end
      delete "/sign-out", to: "sessions#destroy"
    end
  end

  constraints ->(_req) { FeatureFlag.active?(:candidate_accounts) } do
    scope path: "candidate", module: "candidates", as: "candidate" do
      resources :saved_courses, only: %i[index create destroy], path: "saved-courses" do
        post :undo, on: :collection
        get :sign_in, on: :collection
        get :after_auth, on: :collection

        resource :note, only: %i[edit update destroy], controller: "notes" do
          post :undo
        end
      end
      resource :account, only: %i[show destroy] do
        get :delete
      end
      resources :recent_searches, only: [:index], path: "recent-searches" do
        delete :clear_all, on: :collection
        post :undo, on: :collection
      end

      constraints ->(_req) { FeatureFlag.active?(:email_alerts) } do
        resources :email_alerts, only: %i[index new create], path: "email-alerts" do
          get "sign-in", on: :collection, as: :sign_in
        end

        get "email-alerts/:token/unsubscribe",
            to: "email_alerts#confirm_unsubscribe",
            as: :confirm_unsubscribe_email_alert
        delete "email-alerts/:token/unsubscribe",
               to: "email_alerts#unsubscribe",
               as: :unsubscribe_email_alert
      end
    end
  end

  get "/email-alerts/:token/unsubscribe",
      to: "candidates/email_alerts#unsubscribe_from_email",
      as: :unsubscribe_email_alert_from_email
  delete "/email-alerts/:token/unsubscribe",
         to: "candidates/email_alerts#confirm_unsubscribe_from_email"

  get "/maintenance", to: "pages#maintenance", as: "maintenance"
  get "/cycles", to: "switcher#cycles", as: :cycles
  post "/cycles", to: "switcher#update", as: :switch_cycle_schedule

  resource :cookie_preferences, only: %i[show update], path: "/cookies", as: :cookies
  resource :sitemap, only: :show
  resource :feedbacks, only: %i[new create], path: "/feedback", as: :feedback

  scope via: :all do
    match "/404", to: "errors#not_found"
    match "/500", to: "errors#internal_server_error"
    match "/403", to: "errors#forbidden"
  end
end
