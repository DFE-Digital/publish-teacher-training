# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Publish fee updates", service: :publish, travel: mid_cycle(2027) do
  include DfESignInUserHelper

  let(:user) { create(:user, :with_provider) }
  let(:provider) { user.providers.first }
  let(:course) { create(:course, provider:, fee_uk_eu: 9000, enrichments: [build(:course_enrichment, :v1)]) }
  let(:other) { create(:course, provider:, fee_uk_eu: 8000) }
  let(:edit_path) do
    fields_fees_and_financial_support_publish_provider_recruitment_cycle_course_path(
      provider.provider_code, provider.recruitment_cycle_year, course.course_code
    )
  end
  let(:course_path) { publish_provider_recruitment_cycle_course_path(provider.provider_code, provider.recruitment_cycle_year, course.course_code) }
  let(:preview_path) { preview_publish_provider_recruitment_cycle_course_path(provider.provider_code, provider.recruitment_cycle_year, course.course_code) }

  before { login_user(user) }

  def hidden(name)
    response.parsed_body.at_css("input[name='#{name}']")["value"]
  end

  def edit(fee = "9500", preview: false)
    get edit_path
    patch edit_path, params: {
      source_token: hidden("source_token"),
      publish_fields_fees_and_financial_support_form: { fee_uk_eu: fee, goto_preview: preview },
    }
    @options = response.location
  end

  def review(scope = "all", preview: false)
    edit(preview:)
    patch @options, params: { courses: { scope: } }
    @review = response.location
    follow_redirect!
    @token = hidden("review_token")
    @cancel = response.parsed_body.at_xpath("//form[button[normalize-space(.)='Cancel']]")["action"]
  end

  def confirm
    patch @review, params: { review_token: @token }
  end

  it "rejects a changed source between opening the edit page and submitting it" do
    get edit_path
    course.update!(fee_uk_eu: 9750)
    patch edit_path, params: { source_token: hidden("source_token"), publish_fields_fees_and_financial_support_form: { fee_uk_eu: "9500" } }

    expect(response).to redirect_to(edit_path)
    expect(course.reload.fee_uk_eu).to eq(9750)
  end

  it "does not let a user open a fee edit for an apprenticeship or a withdrawn course" do
    [create(:course, provider:, funding: :apprenticeship), create(:course, :withdrawn, provider:)].each do |ineligible|
      get fields_fees_and_financial_support_publish_provider_recruitment_cycle_course_path(
        provider.provider_code, provider.recruitment_cycle_year, ineligible.course_code
      )
      expect(response).to have_http_status(:not_found)
    end
  end

  it "rechecks eligibility before saving and never writes a withdrawn target" do
    other
    review
    create(:course_enrichment, :withdrawn, course: other)
    confirm
    expect(response).to have_http_status(:unprocessable_content)
    expect(course.reload.fee_uk_eu).to eq(9000)
    expect(other.reload.fee_uk_eu).to eq(8000)
  end

  it "rejects an unknown scope, skips no steps and ignores forged course ids and fee fields" do
    other
    edit
    patch @options, params: { courses: { scope: "salary" } }
    expect(response).to have_http_status(:unprocessable_content)
    @review = @options.sub(%r{/courses\z}, "/check_answers")
    patch @review
    expect(response).to redirect_to(@options)

    patch @options, params: { courses: { scope: "only_this_course" } }
    follow_redirect!
    patch @review, params: { review_token: hidden("review_token"), courses: { scope: "all" }, ids: [other.id], fee_uk_eu: 1 }
    expect(course.reload.fee_uk_eu).to eq(9500)
    expect(other.reload.fee_uk_eu).to eq(8000)
  end

  it "requires a fresh review if a course joins the selection or another editor changes its fees" do
    review
    other
    confirm
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("no longer match your review")
    @token = hidden("review_token")
    other.update!(fee_uk_eu: 9100)
    confirm
    expect(response).to have_http_status(:unprocessable_content)
    expect(course.reload.fee_uk_eu).to eq(9000)
    expect(course.enrichments.first.version).to eq(1)
    expect(other.reload.fee_uk_eu).to eq(9100)
  end

  it "does not apply a stale tab's confirmation to a new selection" do
    other
    review
    patch @options, params: { courses: { scope: "only_this_course" } }
    confirm
    expect(response).to have_http_status(:unprocessable_content)
    expect(course.reload.fee_uk_eu).to eq(9000)
    expect(other.reload.fee_uk_eu).to eq(8000)
  end

  it "expires a cancelled edit and keeps another user of the same provider out" do
    review
    login_user(create(:user, :with_provider, provider:))
    confirm
    expect(response).to redirect_to(edit_path)
    login_user(user)
    delete @cancel
    confirm
    expect(response).to redirect_to(edit_path)
    expect(course.reload.fee_uk_eu).to eq(9000)
  end

  it "lets an authorised editor cancel after another edit without losing the preview return" do
    review(preview: true)
    wizard = Publish::FeeUpdateWizard.for(course:, user:, state_key: URI(@options).path.split("/")[-2])
    expect(wizard.state_store.read).to include(scope: "all")
    course.update!(fee_uk_eu: 9600)
    delete @cancel
    expect(response).to redirect_to(preview_path)
    expect(flash[:warning]).to be_nil
    expect(wizard.state_store.read).to be_empty
    expect(course.reload.fee_uk_eu).to eq(9600)
  end

  it "lets an authorised editor cancel even after expiry" do
    review(preview: true)
    travel 25.hours do
      login_user(user)
      delete @cancel
      expect(response).to redirect_to(preview_path)
      expect(flash[:warning]).to be_nil
    end
  end

  it "only clears the cancelling user's own answers" do
    review
    login_user(create(:user, :with_provider, provider:))
    delete @cancel
    expect(response).to redirect_to(course_path)
    login_user(user)
    confirm
    expect(course.reload.fee_uk_eu).to eq(9500)
  end

  it "still rejects confirmation after another editor changes the source" do
    other
    review
    course.update!(fee_uk_eu: 9600)
    confirm
    expect(response).to redirect_to(edit_path)
    expect(flash[:warning]).to be_present
    expect(course.reload.fee_uk_eu).to eq(9600)
    expect(other.reload.fee_uk_eu).to eq(8000)
  end

  it "exits a completed preview journey on Back and repeat confirmation without writing twice" do
    review(preview: true)
    confirm
    expect(response).to redirect_to(preview_path)
    get @options
    expect(response).to redirect_to(preview_path)
    expect(flash[:warning]).to be_nil
    expect { confirm }.not_to(change { course.reload.changed_at })
    expect(response).to redirect_to(preview_path)
    expect(flash[:warning]).to be_nil
  end

  it "rechecks provider access at confirmation" do
    review
    login_user(create(:user, :with_provider))
    confirm
    expect(response).not_to have_http_status(:ok)
    expect(course.reload.fee_uk_eu).to eq(9000)
  end

  it "does not accept an expired or tampered review" do
    review
    patch @review, params: { review_token: "forged" }
    expect(response).to have_http_status(:unprocessable_content)
    travel 25.hours do
      login_user(user)
      confirm
      expect(response).to redirect_to(edit_path)
      expect(flash[:warning]).to be_present
    end
    expect(course.reload.fee_uk_eu).to eq(9000)
  end

  it "allows an unchanged single save to upgrade the draft and prevents a repeat" do
    edit("9000")
    patch @options, params: { courses: { scope: "all" } }
    expect(response).to have_http_status(:unprocessable_content)
    patch @options, params: { courses: { scope: "only_this_course" } }
    @review = response.location
    follow_redirect!
    @token = hidden("review_token")
    expect(course.enrichments.first.version).to eq(1)
    confirm
    expect(course.enrichments.reload.first.version).to eq(2)
    expect { confirm }.not_to(change { course.reload.changed_at })
    expect(response).to redirect_to(course_path)
    expect(flash[:warning]).to be_nil
  end

  it "rolls back fees and draft upgrades if another course cannot save" do
    course.update!(name: "Art")
    other.update!(name: "Maths")
    other.update_column(:qualification, :pgce)
    review
    confirm
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("No changes have been saved")
    expect(course.reload.fee_uk_eu).to eq(9000)
    expect(course.enrichments.first.version).to eq(1)
    expect(other.reload.fee_uk_eu).to eq(8000)
  end
end
