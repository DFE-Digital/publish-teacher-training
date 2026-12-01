require "rails_helper"

RSpec.describe "Support console deleting a candidate" do
  let(:user) { create(:user, :admin) }

  before { sign_in_system_test(user:) }

  scenario "user deletes a candidate" do
    candidate = create(:candidate)
    allow(Candidates::DeleteService).to receive(:call).and_call_original

    visit details_support_candidate_path(candidate)
    click_link_or_button "Delete this candidate"
    click_link_or_button "Remove candidate"

    expect(page).to have_current_path(support_candidates_path)
    expect(page).to have_content("Candidate deleted")
    expect(Candidates::DeleteService).to have_received(:call).with(candidate:)
  end
end
