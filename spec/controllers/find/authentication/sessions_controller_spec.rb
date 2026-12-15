# frozen_string_literal: true

require "rails_helper"

module Find
  module Authentication
    describe SessionsController do
      let(:candidate) { create(:candidate) }

      before do
        FeatureFlag.activate(:candidate_accounts)
        request.host = URI(Settings.find_url).host
      end

      describe "#destroy" do
        before do
          CandidateAuthHelper.mock_auth(email_address: candidate.email_address)
        end

        context "existing database candidate" do
          before do
            session_key = SecureRandom.hex(32)
            candidate.sessions.create!(session_key:, id_token: "id_token")
            cookies.signed[Settings.cookies.candidate_session.name] = session_key
          end

          it "redirects to the find root url" do
            post :destroy
            expect(response).to redirect_to(find_root_path)
          end

          it "destroys the candidate's session record" do
            expect { post :destroy }.to change { candidate.sessions.count }.from(1).to(0)
          end

          it "sets a sign out flash message" do
            post :destroy
            expect(flash[:success]).to eq(I18n.t("find.authentication.sessions.sign_out"))
          end

          context "when One Login is enabled" do
            before do
              allow(Settings.one_login).to receive(:enabled).and_return(true)
            end

            it "redirects to the One Login end-session endpoint" do
              post :destroy
              expect(response).to be_redirect
              expect(response.location).to start_with(Settings.one_login.logout_url)
            end

            it "still destroys the candidate's session record" do
              expect { post :destroy }.to change { candidate.sessions.count }.from(1).to(0)
            end
          end
        end

        context "when there is no active session" do
          it "redirects to the find root url" do
            post :destroy
            expect(response).to redirect_to(find_root_path)
          end

          it "does not raise" do
            expect { post :destroy }.not_to raise_error
          end
        end
      end

      describe "#callback" do
        before do
          CandidateAuthHelper.mock_auth(email_address: candidate.email_address)
        end

        let(:request_callback) do
          request.env["omniauth.auth"] = OmniAuth.config.mock_auth[:"find-developer"]
          get :callback, params: { provider: "find-developer" }
        end

        it "protects against redirecting to other hosts" do
          request.env["omniauth.origin"] = "https://fake.com"
          expect { request_callback }.to(raise_error(ActionController::Redirecting::OpenRedirectError))
        end

        context "existing database candidate with authentication" do
          let(:candidate) { create(:find_developer_candidate) }

          it "does not store candidate data in the cookie session" do
            request_callback
            expect(session["candidate"]).to be_nil
          end

          it "creates a database session record" do
            expect { request_callback }.to change { candidate.sessions.reload.count }.by(1)
          end

          it "records the sign-in and clears a pending inactivity warning" do
            candidate.update!(last_signed_in_at: 3.years.ago, inactivity_email_sent_at: 1.week.ago)

            freeze_time do
              request_callback

              expect(candidate.reload).to have_attributes(last_signed_in_at: Time.current, inactivity_email_sent_at: nil)
            end
          end

          it "does not create a new candidate" do
            candidate
            expect { request_callback }.not_to change(Candidate, :count)
          end

          it "stores subject_key in the candidate's authentication" do
            request_callback
            expect(candidate.authentications.last.subject_key).to eq("sign_in_user_id")
          end

          it "redirects to the find root page" do
            request_callback
            expect(response).to redirect_to(find_root_path)
          end

          it "sets a sign in flash message" do
            request_callback
            expect(flash[:success]).to eq(I18n.t("find.authentication.sessions.sign_in"))
          end

          it "redirects to a same-host omniauth origin when present" do
            request.env["omniauth.origin"] = "#{find_root_url}results"
            request_callback
            expect(response).to redirect_to("#{find_root_url}results")
          end

          it "falls back to the return_to_after_authenticating path when no origin is set" do
            request.env["omniauth.auth"] = OmniAuth.config.mock_auth[:"find-developer"]
            get :callback,
                params: { provider: "find-developer" },
                session: { "return_to_after_authenticating" => "/results" }
            expect(response).to redirect_to("/results")
          end

          it "prefers a fresh return_to_after_authenticating path over the OmniAuth origin" do
            request.env["omniauth.origin"] = find_root_url
            request.env["omniauth.auth"] = OmniAuth.config.mock_auth[:"find-developer"]

            get :callback,
                params: { provider: "find-developer" },
                session: {
                  "return_to_after_authenticating" => {
                    "path" => "/results?location=Manchester&order=distance",
                    "stored_at" => Time.current.to_i,
                  },
                }

            expect(response).to redirect_to("/results?location=Manchester&order=distance")
            expect(session["return_to_after_authenticating"]).to be_nil
          end

          it "ignores an expired return_to_after_authenticating path" do
            request.env["omniauth.origin"] = find_root_url
            request.env["omniauth.auth"] = OmniAuth.config.mock_auth[:"find-developer"]

            get :callback,
                params: { provider: "find-developer" },
                session: {
                  "return_to_after_authenticating" => {
                    "path" => "/results?location=Manchester",
                    "stored_at" => 31.minutes.ago.to_i,
                  },
                }

            expect(response).to redirect_to(find_root_url)
            expect(session["return_to_after_authenticating"]).to be_nil
          end

          it "ignores an external return_to_after_authenticating URL" do
            request.env["omniauth.origin"] = find_root_url
            request.env["omniauth.auth"] = OmniAuth.config.mock_auth[:"find-developer"]

            get :callback,
                params: { provider: "find-developer" },
                session: {
                  "return_to_after_authenticating" => {
                    "path" => "https://fake.com/results",
                    "stored_at" => Time.current.to_i,
                  },
                }

            expect(response).to redirect_to(find_root_url)
          end
        end

        context "candidate without an existing authentication" do
          let(:candidate) { build(:candidate) }

          it "signs the candidate up by creating a candidate record" do
            expect { request_callback }.to change(Candidate, :count).by(1)
          end

          it "creates a database session" do
            expect { request_callback }.to change(Session, :count).by(1)
          end

          it "redirects to the find root page" do
            request_callback
            expect(response).to redirect_to(find_root_path)
          end

          it "stores subject_key in the new candidate's authentication" do
            request_callback
            new_candidate = Candidate.find_by(email_address: candidate.email_address)
            expect(new_candidate.authentications.last.subject_key).to eq("sign_in_user_id")
          end
        end

        context "candidate deleted before signing in" do
          let(:candidate) { create(:find_developer_candidate) }

          it "reports the sign-in as failed" do
            Candidate.where(id: candidate.id).delete_all

            request_callback

            expect(flash[:warning]).to eq(I18n.t("find.authentication.sessions.authentication_error"))
          end
        end

        context "candidate deleted while signing in" do
          before do
            allow(Find::CandidateAuthenticator).to receive(:new).and_return(instance_double(Find::CandidateAuthenticator, call: candidate))
            Candidate.where(id: candidate.id).delete_all
          end

          it "writes no session and reports the sign-in as failed" do
            request_callback

            expect(Session.where(sessionable_type: "Candidate", sessionable_id: candidate.id)).to be_empty
            expect(response).to redirect_to(find_root_path)
            expect(flash[:warning]).to eq(I18n.t("find.authentication.sessions.authentication_error"))
          end
        end
      end
    end
  end
end
