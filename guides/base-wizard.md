# BaseWizard

`BaseWizard` is a base class for a common kind of [dfe-wizard](https://github.com/DFE-Digital/dfe-wizard): one or more form pages in a fixed order, a check answers page, and a single save at the end. A subclass declares its steps, its commit operation and two path methods. The base class sets up everything else.

For dfe-wizard in general, see [wizards.md](wizards.md).

## Why it exists

dfe-wizard is built for journeys that branch. A journey that does not branch still needs all of its parts set up by hand. Before this class, the Support add user wizard had about 200 lines of setup and 60 lines of logic that were specific to adding a user. The setup was:

- a wizard class with a steps graph, a steps operator, a route strategy and the return-to-review hooks
- a cache repository and an empty state store
- an empty check answers step
- a controller with `new`, `show` and `update` actions and the wiring between them
- a `show` view and three routes

Each new journey of this kind copied all of that again.

Older journeys of this kind use `BaseForm` and `Stores::*` instead. Those keep answers in one stash for each user and form. If someone runs the same journey in two tabs, the tabs share one stash and overwrite each other. `BaseWizard` gives each journey its own `state_key`, so tabs stay apart.

## When to use it

Use it when all of these are true:

- The steps always come in the same order. No answer changes which step comes next.
- The journey ends on a check answers page.
- Nothing is saved to the database until the user confirms on check answers.
- The answers fit in the cache for up to 24 hours.

Good examples are adding a user and onboarding a provider.

## When not to use it

- **The journey branches.** For example, "if they pick X, skip step 3". Use dfe-wizard directly, as the course wizard and the A levels wizard do. Do not add branching to the base class, because that would rebuild the gem.
- **There is no check answers page.** The commit runs on check answers. A journey that saves on its last form page is a different shape.
- **Each page saves as you go.** Edit pages that update a record on every submit do not need a wizard.
- **The check answers page needs other actions.** An example is removing an item from a list. You can add an action to your controller that writes to `wizard.state_store`, but the base class does not help with it.
- **The journey edits an existing record.** Edit journeys are not supported. An edit journey needs routes for one record, answers filled from the record, a commit that updates instead of creates, and a way to save one page without going through every step. Edit support is being added to the dfe-wizard gem separately. Do not build an edit journey on `BaseWizard` until then.

## The parts

Each row is one layer of a wizard. The parts you write for each wizard are on the left, and the shared parts they plug into are on the right. The diagram uses provider onboarding as the example.

```mermaid
flowchart TB
  subgraph legend["Key: an arrow points to the part it plugs into"]
    direction LR
    key_own["You write for each wizard"]
    key_optional["Optional"]
    key_shared["Shared, written once"]
    key_own ~~~ key_optional ~~~ key_shared
  end

  subgraph routing["Routes"]
    direction LR
    routes["resource :onboarding"] -- uses --> concern["concerns :base_wizard"]
  end

  subgraph control["Controller"]
    direction LR
    controller["OnboardingsController<br/>authorize_wizard, wizard_class,<br/>wizard_context, wizard_success_message"] -- includes --> controller_concern["BaseWizardController<br/>new, show, update, complete"]
  end

  subgraph views["Views"]
    direction LR
    presenter["CheckAnswersPresenter"] -. rows .-> partials["Step partials<br/>_provider_details, _contact_details,<br/>_check_answers"]
    partials -- rendered by --> layout["base_wizards/show<br/>Back, form, errors, Cancel"]
  end

  subgraph model["Wizard"]
    direction LR
    locales["Locale entries"] -. labels and errors .-> steps["Steps<br/>ProviderDetails, ContactDetails"]
    steps -- step --> wizard["AddProviderWizard<br/>build_step_path, build_exit_path"]
    operation["Operations::CreateProvider"] -- commit_with --> wizard
    wizard -- inherits --> base["BaseWizard<br/>steps graph, check answers step,<br/>commit, routes, return to review"]
  end

  subgraph storage["Storage"]
    direction LR
    store["BaseWizard::StateStore"] -- reads and writes --> cache[("Rails.cache<br/>key: wizard, context, owner, state_key")]
  end

  legend ~~~ routing
  routing -- routes to --> control
  control -- renders --> views
  views -- reads answers from --> model
  model -- keeps answers in --> storage

  classDef sharedPart fill:#e8f1f8,stroke:#1d70b8,color:#0b0c0c
  classDef ownPart fill:#fff7e6,stroke:#f47738,color:#0b0c0c
  classDef optional fill:#fff7e6,stroke:#f47738,stroke-dasharray: 5 5,color:#0b0c0c
  class key_shared,concern,controller_concern,layout,base,store,cache sharedPart
  class key_own,routes,controller,wizard,steps,operation,partials,locales ownPart
  class key_optional,presenter optional

  style legend fill:#ffffff,stroke:#b1b4b6
  style routing fill:#f3f2f1,stroke:#b1b4b6
  style control fill:#f3f2f1,stroke:#b1b4b6
  style views fill:#f3f2f1,stroke:#b1b4b6
  style model fill:#f3f2f1,stroke:#b1b4b6
  style storage fill:#f3f2f1,stroke:#b1b4b6
```

## What the base class does for you

| Part | Where | What it does |
|---|---|---|
| Steps graph | `BaseWizard#steps_processor` | Chains your steps in order, then `:check_answers`, then `:exit`. |
| Check answers step | `BaseWizard::CheckAnswers` | A step with no fields. It is not valid while a form step is not answered, so the commit does not run. |
| Commit | `BaseWizard#steps_operator` | When check answers is submitted, validates the check answers step, then runs your commit operation. Form steps use the gem defaults, validate then persist. |
| State store | `BaseWizard::StateStore` | The gem state store, with an accessor for each step attribute. |
| Repository | `BaseWizard.repository_for` | A `Rails.cache` repository. The key is the wizard class, each context key and value sorted by key, the owner, and the `state_key`, joined with `:`. Values are escaped, so two different contexts cannot give the same key. The class name is used as it is, so two classes cannot share a key. A blank owner raises an `ArgumentError`. For example, `Support::AddProviderWizard:recruitment_cycle_year=2027:owner=42:state_key=<uuid>`. Answers expire after 24 hours. |
| Routes for steps | `BaseWizard#route_strategy` | Calls your two path methods. |
| Change links | `#handle_return_to_review`, `#handle_back_to_review` | A Change link from the check answers presenter adds `return_to_review` to the URL. Continue then returns to check answers, if every step before check answers is valid. Back returns to check answers if every step before the current step is valid and the saved answer on the current step is valid, also after an edit on the current step fails validation. |
| Empty submits | `#extract_step_params_from_request` | A GET, or a check answers submit, has no step params. This returns no params without the gem's "Parameter extraction failed" log line. |
| Controller actions | `BaseWizardController` | `new` starts a journey with a new `state_key` and redirects to the first step. `show` renders a step. `update` saves the step, then goes to the next step or commits. A step in the URL that has no page, such as a mistyped step or `exit`, gives a 404. `show` on a step whose earlier steps are not all valid redirects to the first step that is not valid. A check answers submit with an answer that is no longer valid redirects to the step of that answer, with `show_errors`, so the errors show next to the fields. |
| Page layout | `app/views/base_wizards/show.html.erb` | Back link from `#back_link_path`, form, error summary, the step partial and a Cancel link. |
| Routes | `concerns :base_wizard` in `config/routes.rb` | `new`, plus `GET` and `PATCH` on `wizard/:state_key/:step`. |

## What you write

| Part | Notes |
|---|---|
| Step classes | One for each form page. Attributes, validations and `permitted_params`. |
| A commit operation | Reads the answers and saves the record. Puts errors on `:base` of the check answers step if the save fails. |
| The wizard subclass | `step` for each page, `commit_with`, `build_step_path` and `build_exit_path`. |
| The controller | Includes `BaseWizardController` and defines `authorize_wizard`, `wizard_class`, `wizard_context` and `wizard_success_message`. |
| One routes line | `concerns :base_wizard, controller: "..."` inside a `resource` or `resources` block. |
| Step partials | One for each form step, and one for check answers. |
| A check answers presenter | Gives the rows of the check answers page. Optional, but it saves building each row by hand. |
| Error messages | Under the step class names in `config/locales/en.yml`. |
| Specs | Step specs for validations, and a system spec for the journey. |

## Assumptions

- **Attribute names are unique across the steps of a wizard.** The gem stores every answer in one flat hash, and finds the step for an attribute by its name. Two steps with an `email` attribute would overwrite each other. `step` raises an `ArgumentError` when the class loads if a step reuses an attribute name.
- **`check_answers` and `exit` are not step ids you can use.** `BaseWizard` adds these steps itself. `step` raises an `ArgumentError` if you declare one.
- **`completed` and `completed_at` are not attribute names you can use.** The completed marker uses them. `step` raises an `ArgumentError` if a step has one.
- **Every wizard must call `commit_with`.** A wizard without it raises `NotImplementedError` when it is created.
- **Answers live in `Rails.cache`.** Production uses Solid Cache, which every pod shares. In development the cache is `:null_store` unless you run `bin/rails dev:cache`. With `:null_store`, every answer is lost between requests. Each step after the first then goes to the exit page with the expired message.
- **The shared Cancel link leaves answers in the cache for 24 hours.** Publish fee updates use a separate Cancel action that clears the editor’s answers and returns to the course or preview, even after expiry or a concurrent edit. Back from course selection returns to the fees form with the answers intact.
- **A successful commit replaces the answers with a completed marker.** The marker expires after 1 hour. Until then, Back and a second submit go to the exit page with no message, not to the expired message.
- **A journey with no saved answers goes to the exit page.** On any step after the first, the user goes to the exit page with the message "Your answers are no longer available. Start again." This happens when the answers expired after 24 hours, when the `state_key` is not known or belongs to another user, and when a finished journey's marker expired after 1 hour. The first step with nothing saved is a new journey, so it opens as normal.
- **The context identifies the scope of the journey.** `wizard_context` must give the same hash on every request of a journey, usually from route params. Its values go into the cache key.
- **The answers belong to the current user.** `wizard_owner` in the controller gives `current_user.id` by default, and it goes into the cache key. A person who opens a copied wizard URL finds no answers. On any step after the first, that person goes to the exit page with the expired message. Override `wizard_owner` only for a controller with no `current_user`.
- **The route params are `state_key` and `step`.** The routes concern gives these. If you write the routes by hand, use the same names.
- **Step partials are at `<controller_path>/steps/_<step_id>.html.erb`.** The check answers partial is `_check_answers.html.erb`.
- **The form scope is the step id.** Params arrive as `params[:provider_details]`, not as a model param key.
- **A step opens only when every step before it is valid.** This applies to check answers too. A journey with a step that is not answered goes to the first step that is not valid. This redirect shows no errors.
- **An answer can stop being valid after its page.** An example is an email that another user takes before check answers is submitted. The submit then goes to the step of the first answer that is not valid, with `return_to_review` and `show_errors`. The step shows its errors next to its fields. Continue returns to check answers. Back goes to the previous step, because check answers would send the user straight back. On the first step there is no Back link, and Cancel is the way out.
- **Step error messages must be full sentences.** The error summary shows each message as it is, with no field name. A fragment such as "has already been taken" does not say which answer is wrong. Write messages such as "Enter a first name".
- **Continue and Back return to check answers only when the earlier steps are valid.** Continue checks every step before check answers. Back checks every step before the current step. If a Change link is followed on a journey with a step that is empty or no longer valid, Continue and Back go to the next or previous step instead.

## Step by step: provider onboarding

This walks through an example wizard, `Support::AddProviderWizard`. This wizard is not in the app. It has two form pages, provider details and contact details, then check answers. When the user confirms, it creates a provider in the recruitment cycle.

### 1. Write a step class for each page

A step includes `DfE::Wizard::Step`, declares its attributes and validations, and lists its `permitted_params`. The step can reach the wizard through `wizard`.

```ruby
# app/wizards/support/add_provider_wizard/steps/provider_details.rb
class Support::AddProviderWizard
  module Steps
    class ProviderDetails
      include DfE::Wizard::Step

      attribute :provider_name, :string
      attribute :provider_code, :string
      # ...

      validates :provider_name, presence: true, length: { maximum: 100 }
      validate :provider_code_taken

      def self.permitted_params
        %i[provider_name provider_code ukprn accredited accredited_provider_number provider_type urn]
      end

    private

      def provider_code_taken
        return if provider_code.blank?

        errors.add(:provider_code, :taken) if Provider.exists?(recruitment_cycle: wizard.recruitment_cycle, provider_code: provider_code.upcase)
      end
    end
  end
end
```

`Steps::ContactDetails` follows the same pattern for email, telephone, website and address. Its attribute names do not repeat any in `ProviderDetails`.

Keep form values as strings where the view compares them. For example, the radio buttons for `accredited` use `"1"` and `"0"`, so the attribute is `:string` and `accredited?` casts it.

### 2. Write the commit operation

The operation runs when check answers is submitted. `@wizard.step(:id)` gives a step filled from the saved answers. Return `{ success: true }` when it saves. Otherwise, add the errors to `:base` of the step, so that check answers shows them. Do not use an attribute or step id as the key. A check answers error keyed by a step id sends the user to that step, and the step does not show a commit error.

```ruby
# app/wizards/support/add_provider_wizard/operations/create_provider.rb
class Support::AddProviderWizard
  module Operations
    class CreateProvider
      def initialize(repository:, step:)
        @step = step
        @wizard = step.wizard
      end

      def execute
        provider = @wizard.recruitment_cycle.providers.new(provider_attributes)

        if provider.save
          @wizard.created_provider = provider
          { success: true }
        else
          provider.errors.full_messages.each { |message| @step.errors.add(:base, message) }
          { success: false, errors: @step.errors }
        end
      end

    private

      def provider_attributes
        provider_details = @wizard.step(:provider_details).serializable_data
        contact_details = @wizard.step(:contact_details).serializable_data

        provider_details
          .merge(contact_details)
          .merge("organisations_attributes" => [{ name: provider_details["provider_name"] }])
      end
    end
  end
end
```

The `repository:` argument is part of the gem's operation interface. You can ignore it.

### 3. Write the wizard

Declare the steps in order, the commit operation, and the two path methods. `context` holds the values from `wizard_context` in the controller. `state_key` is the key of this journey.

```ruby
# app/wizards/support/add_provider_wizard.rb
module Support
  class AddProviderWizard < BaseWizard
    step :provider_details, Steps::ProviderDetails
    step :contact_details, Steps::ContactDetails
    commit_with Operations::CreateProvider

    attr_accessor :created_provider

    def recruitment_cycle
      @recruitment_cycle ||= RecruitmentCycle.find_by!(year: context[:recruitment_cycle_year])
    end

    def build_step_path(helpers, step_id, **options)
      helpers.wizard_support_recruitment_cycle_providers_onboarding_path(
        context[:recruitment_cycle_year],
        state_key:,
        step: step_id,
        **options,
      )
    end

    def build_exit_path(helpers)
      helpers.support_recruitment_cycle_providers_path(context[:recruitment_cycle_year])
    end
  end
end
```

`build_step_path` must pass `**options` on. That is how Change links add `return_to_review`. The exit path is where Back goes from the first step, and where Cancel goes.

`recruitment_cycle` and `created_provider` are specific to this wizard. Add methods like these when steps or the operation need shared data.

### 4. Write the controller

Include the concern and define four methods. `authorize_wizard` is the access check. The concern runs it before it builds the wizard, on every action, and raises `NotImplementedError` if you do not define it. In Support, the parent controller already checks that the user is an admin, so the method is empty on purpose. In Publish, call `authorize` there with the policy for the journey. The parent's `authorize_provider` only checks that the user can see the provider. Override `wizard_completed_path` when the journey must end somewhere other than the exit path. Onboarding goes to the new provider. `wizard_completed_path` and `wizard_success_message` run before the answers are replaced with the completed marker, so they can read the answers.

```ruby
# app/controllers/support/providers/onboardings_controller.rb
module Support
  module Providers
    class OnboardingsController < ApplicationController
      before_action :recruitment_cycle

      include BaseWizardController

    private

      # Support::ApplicationController already checks that the user is an admin.
      def authorize_wizard; end

      def wizard_class = AddProviderWizard

      def wizard_context = { recruitment_cycle_year: params[:recruitment_cycle_year] }

      def wizard_success_message = "Organisation added"

      def wizard_completed_path
        support_recruitment_cycle_provider_path(params[:recruitment_cycle_year], wizard.created_provider)
      end
    end
  end
end
```

The views can use `wizard`, `current_step` and `current_step_name`.

### 5. Add the routes

Use the concern inside a `resource` or `resources` block.

```ruby
# config/routes/support.rb
namespace :providers do
  resource :onboarding, only: [] do
    concerns :base_wizard, controller: "onboardings"
  end
end
```

This gives:

| Helper | Path | Action |
|---|---|---|
| `new_support_recruitment_cycle_providers_onboarding_path` | `/support/:year/providers/onboarding/new` | `new` |
| `wizard_support_recruitment_cycle_providers_onboarding_path` | `/support/:year/providers/onboarding/wizard/:state_key/:step` | `show`, `update` |

Link to the `new` path to start a journey.

### 6. Write the step partials

Put one partial for each step in `app/views/support/providers/onboardings/steps/`. The shared layout gives the Back link, the form, the error summary and Cancel. A partial gets `form` and holds the page title, heading, fields and submit button.

```erb
<%# _provider_details.html.erb %>
<%= render PageTitle.new(title: "support.providers.onboardings.new", has_errors: current_step.errors.any?) %>

<h1 class="govuk-heading-l">
  <span class="govuk-caption-l">Add organisation</span>
  Organisation details
</h1>

<%= form.govuk_text_field :provider_name, label: { text: "Provider name", size: "s" } %>
<%# ... %>

<%= form.govuk_submit %>
```

For the check answers rows, write a presenter that includes the gem's `DfE::Wizard::CheckAnswersPresenter`. `rows_for` gives a row for each attribute. Each row has a `label` from `human_attribute_name`, a `formatted_value` and a `change_path` that already includes `return_to_review`. Override `format_value` to change how a value shows.

```ruby
# app/wizards/support/add_provider_wizard/check_answers_presenter.rb
class Support::AddProviderWizard
  class CheckAnswersPresenter
    include DfE::Wizard::CheckAnswersPresenter

    def contact_rows
      rows_for(:contact_details, %i[email telephone website full_address])
    end

    # "Email address" becomes "email address", for the Change link.
    def visually_hidden_text(row)
      row.label.sub(/\A[A-Z](?=[a-z])/, &:downcase)
    end
  end
end
```

Put the labels under the step class names in `config/locales/en/activemodel.yml`:

```yaml
en:
  activemodel:
    attributes:
      support/add_provider_wizard/steps/contact_details:
        email: Email address
```

The check answers partial renders the rows:

```erb
<%# _check_answers.html.erb %>
<% presenter = Support::AddProviderWizard::CheckAnswersPresenter.new(wizard) %>

<%= render GovukComponent::SummaryListComponent.new do |component|
      presenter.contact_rows.each do |answer|
        component.with_row do |row|
          row.with_key(text: answer.label)
          row.with_value(text: answer.formatted_value)
          row.with_action(text: "Change", href: answer.change_path, visually_hidden_text: presenter.visually_hidden_text(answer))
        end
      end
    end %>

<%= form.govuk_submit(t("support.providers.add")) %>
```

### 7. Add the error messages

Errors are looked up under the step class name.

```yaml
en:
  activemodel:
    errors:
      models:
        support/add_provider_wizard/steps/provider_details:
          attributes:
            provider_name:
              blank: "Enter a provider name"
            provider_code:
              taken: "Provider code already taken"
```

### 8. Write the specs

- **Step specs** in `spec/wizards/support/add_provider_wizard/steps/`. Mark them `type: :model` to use shoulda-matchers. A step that calls `wizard` needs a real wizard:

  ```ruby
  let(:wizard) do
    Support::AddProviderWizard.new(state_key: "spec", owner: "user-1", context: { recruitment_cycle_year: recruitment_cycle.year })
  end

  subject(:wizard_step) { described_class.new(**params, wizard:) }
  ```

- **A system spec** for the journey, including Change and Back from check answers. URLs contain a `state_key`, so match them with a pattern: `have_current_path(%r{/providers/onboarding/wizard/[^/]+/contact_details\z})`.

You do not need specs for the graph, routes, cache or controller actions. `spec/wizards/base_wizard_spec.rb` covers those.

## Implemented wizards

No wizard uses `BaseWizard` yet. `Support::AddUserWizard` will move to `BaseWizard` in a later change.

## Limitations and gotchas

### Routes

- **The routes of the concern can collide with other routes.** The concern always draws the same names and paths in the block that you put it in: `new_<resource>` at `new`, and `wizard_<resources>` at `wizard/:state_key/:step`. A collision can stop the app from booting, or it can make a route unreachable with no error:

  - **Two wizards in one block: the app does not boot.** The second wizard needs the same route names:

    ```ruby
    resources :users, only: [] do
      concerns :base_wizard, controller: "add_user_wizards"
      concerns :base_wizard, controller: "invite_user_wizards"
    end
    # ArgumentError: Invalid route name, already in use: 'wizard_users'
    ```

  - **The resource has its own `new` action: that action is unreachable, with no error.** The concern is drawn first, so it takes `/users/new` and the `new_user` name. The `new` route of the resource stays in the route table, but no request can get to it. This can happen when you move an existing form to a wizard and keep the old form behind a feature flag.

    ```ruby
    resources :users, only: %i[index new create] do
      concerns :base_wizard, controller: "add_user_wizards"
    end
    # GET /users/new  new_user  add_user_wizards#new
    # GET /users/new            users#new  (not reachable)
    ```

  - **A more general route comes first: the wizard is unreachable, with no error.** A route earlier in the same block, such as `get ":user_id/:section/:id", on: :collection`, matches `/users/wizard/abc/details` before the concern does.

  **Workaround:** wrap each wizard in a resource block of its own, so that its routes cannot collide. Provider onboarding does this. Draw the concern first in its block.

  ```ruby
  namespace :users do
    resource :invitation, only: [] do
      concerns :base_wizard, controller: "invitations"
    end
  end
  resources :users
  # GET /users/new                                users#new
  # GET /users/invitation/new                     users/invitations#new
  # GET /users/invitation/wizard/:state_key/:step  users/invitations#show
  ```

- **The journey can start only from route params, with empty answers.** `new` makes the context from `wizard_context`, which reads route params. Query params are not used, and the first page starts empty. This is a problem for a create journey that starts from a selected record, such as adding a study site from a school that the user found in a search: `/study-sites/new?urn=123456` loses the URN.

  **Workaround:** put the selected record in the path, so that `wizard_context` can read it:

  ```ruby
  resources :schools, only: [], param: :urn do
    resource :study_site, only: [] do
      concerns :base_wizard, controller: "study_site_wizards"
    end
  end
  # GET /schools/:school_urn/study_site/new  new_school_study_site
  ```

  To fill the first page from the selected record, override `new` in your controller, and write the answers before the redirect:

  ```ruby
  def new
    wizard = wizard_class.start(context: wizard_context, owner: wizard_owner)
    wizard.state_store.write(location_name: school.name, postcode: school.postcode)
    redirect_to wizard.current_step_path
  end
  ```

  Write the attributes as a flat hash. If you write them under the step id, as in `details: { location_name: "Oak Academy" }`, they are not used and no error shows.

- **Other actions need routes outside the concern.** An action on check answers, such as removing a school from a list, needs a route of its own.

  **Workaround:** draw the route beside the concern, under the same `wizard/:state_key` path, and add the action to your controller. Give the route `defaults: { step: "check_answers" }`, because the concern builds the wizard from the step in the URL, and without a step it returns a 404. The action reads and writes `wizard.state_store`, and its path helper must include `state_key`.

  ```ruby
  resources :schools, only: [] do
    concerns :base_wizard, controller: "add_school_wizards"
    collection do
      delete "wizard/:state_key/schools/:urn", to: "add_school_wizards#remove_school",
                                               as: :remove_school_wizard, defaults: { step: "check_answers" }
    end
  end
  # DELETE /schools/wizard/:state_key/schools/:urn  remove_school_wizard_schools
  ```

### Controller

- **Put the access check in `authorize_wizard`, not in a `before_action` of your own.** The concern runs `authorize_wizard` before it reads the answers, checks for expired answers or validates the steps. A `before_action` declared after `include BaseWizardController` runs after all of these, so a user who fails it can get a redirect instead of a 403.
