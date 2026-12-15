# frozen_string_literal: true

class FeatureFlags
  def self.all
    [
      [:maintenance_mode, "Puts Find into maintenance mode", "Find and Publish team"],
      [:bursaries_and_scholarships_announced, "Display scholarship and bursary information", "Find and Publish team"],
      [:candidate_accounts, "Enable candidate accounts feature", "Find and Publish team"],
      [:require_authentication_for_find_results, "[EMERGENCY MODE] Require candidates to sign in before viewing Find search results. Enable only during abusive traffic or exceptional load; disable after the incident.", "Find and Publish team"],
      [:email_alerts, "Enable email alerts for candidates", "Find and Publish team"],
      [:course_sites_updated_email_notification, "Send email notifications when a course's associated schools are updated", "Find and Publish team"],
      [:hide_subject_knowledge_enhancement_content, "Hides the subject knowledge enhancement (SKE) content on Find course pages. Government funded SKEs end on 29 September 2026", "Find and Publish team"],
      [:group_search_results, "Group courses of the same subject from the same provider into one card on Find search results", "Find and Publish team"],
      [:api_keys, "Let support users create, search and revoke API keys in the support console", "Find and Publish team"],
      [:api_key_authentication, "Validate public API Authorization headers and record API key use", "Find and Publish team"],
      [:find_analytics_consent, "Show the cookie banner on Find and only load Clarity after analytics consent", "Find and Publish team"],
      [:dfe_sign_in_subject_lookup, "Find Publish and Support users by DfE Sign-in issuer and subject instead of email. While off, sign-in stays by email and logs who would be refused", "Find and Publish team"],
      [:candidate_inactivity_deletion, "Email candidates inactive for 3 years and delete them 4 weeks later", "Find and Publish team"],
    ]
  end
end
