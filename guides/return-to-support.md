# Return to Support

This guide covers `Publish::ReturnToSupport`, the concern that lets a Support admin start a flow in Publish and come back to the Support console when the flow ends.

## Why it exists

Some Support console features duplicated a Publish flow. For example, Support had its own screens to add schools and to remove accredited partnerships. Research with the support team found the duplicates confusing, so product asked for them to be removed. Support now links into the Publish flow instead.

An admin who starts in Support expects to end in Support. Without help, a Publish flow ends on a Publish page, and the admin loses their place in the Support list (page, sort order). `ReturnToSupport` fixes this. It:

- marks the journey as started from Support (`return_to=support`)
- carries the Support state through every step of the Publish flow (`support_return[...]`)
- sends the admin to a Support page chosen by the flow when the flow succeeds
- sends the admin back to the Support page they came from when they leave the flow with Back or Cancel
- leaves the flow unchanged for provider users, who never see `return_to`

Flows that use it today:

| Support page | Publish flow | Return paths module |
| --- | --- | --- |
| Provider users, provider user | Add user, remove user | `ReturnPaths::Users` |
| Provider schools | Add school, add multiple schools, remove school | `ReturnPaths::Schools` |
| Provider accredited providers | Add accredited provider, remove accredited provider | `ReturnPaths::AccreditedPartnerships` |
| Onboarding request | Change onboarding details | `ReturnPaths::ProviderOnboarding` (see [Provider onboarding](#provider-onboarding)) |

## Back and completion

A flow has two ways to end, and each has its own destination.

| Destination | When | Admin from Support | Provider user |
| --- | --- | --- | --- |
| `completion_path` | The flow succeeds and redirects. | `support_completion_path(state)` | `publish_completion_path` |
| `back_path` | The admin leaves the flow without finishing it: Cancel, or Back on the first step. | The page in `back_to`. If there is no valid `back_to`, `completion_path`. | `completion_path` |

`completion_path` goes to one page for each side of a flow. `back_path` can go to more than one page, because more than one Support page can link into the same flow. Remove user has three back destinations:

| Started from | Back and Cancel go to | How |
| --- | --- | --- |
| Support user page | That Support user page | The link passes `back_to` |
| Support users list | The Support users list, with the same page and sort | The link does not pass `back_to`, so `back_path` uses `completion_path` |
| Publish user page | The Publish user page | `user_delete_return_path` in `Publish::UsersController` |

After the removal, the Support user page does not exist. That is why completion always goes to the list, and only Back and Cancel use `back_to`.

### `back_to`

`back_to` goes under `support_return`, with the rest of the Support state. It holds the relative path of the Support page to go back to. Give it to `publish_return_to_support_params` with the `back_to:` keyword.

```erb
delete_publish_provider_user_path(
  provider_code: @provider.provider_code,
  id: @provider_user.id,
  **publish_return_to_support_params(
    back_to: support_recruitment_cycle_provider_user_path(
      @provider.recruitment_cycle_year,
      @provider,
      @provider_user,
    ),
    recruitment_cycle_year: @provider.recruitment_cycle_year,
  ),
)
```

A Support link adds `back_to` only when Back and Cancel must go to a different page from completion. Links that do not add it get `completion_path` for Back and Cancel.

`back_path` reads `back_to` with Rails `url_from`. `url_from` accepts a path that starts with `/`, or a URL on the same host. It returns `nil` for a URL on another host, a path that starts with `//`, a path that does not start with `/`, or a `javascript:` URL, and `back_path` then uses `completion_path`.

`support_return_params` passes `back_to` on with the rest of `support_return`, so it is available on every step of the flow.

A link with a top-level `back_to` param does not work. The concern ignores it, and `back_path` uses `completion_path`.

### Rules

- **Use `back_path` only in links.** Do not `redirect_to back_path`. `back_to` comes from the query string, so a redirect built from it is an open redirect if `url_from` ever lets a bad value through. Every redirect after success uses `completion_path`, which the flow builds from its own routes.
- **Use `back_path` for Back only on the first page of the flow.** On the second and later steps, Back goes to the previous step, with `**support_return_params`. Cancel on later steps uses `completion_path` in the current flows.
- **Completion never uses `back_to`.** After a removal, the page in `back_to` can show the record that was removed. The concern removes `back_to` from the state before it calls `support_completion_path`, so the flow decides where completion goes.

## How it works

```
Support page                                                    Support page that
/support/.../users/42                                           the flow chooses
       |                                                               ^
       |  ?return_to=support                                           |
       |  &support_return[page]=3                                      |
       |  &support_return[back_to]=/support/.../users/42 (optional)    |
       +--------> step 1 --> step 2 --> ... --> finish -- redirect_to completion_path
                    |                     (every link, form and redirect
                    |                      passes **support_return_params)
                    +-- Cancel / Back --> back_path --> /support/.../users/42
```

The parts:

| Part | Where | What it does |
| --- | --- | --- |
| `publish_return_to_support_params(back_to: nil, **state)` | `app/helpers/support/publish_return_helper.rb` | Used on **Support** pages. Builds `{ return_to: "support", support_return: { back_to:, **state } }` for the link into Publish, without blank values. |
| `Publish::ReturnToSupport` | `app/controllers/concerns/publish/return_to_support.rb` | Used in **Publish** controllers. Reads the params and gives you the methods below. |
| `returning_to_support?` | concern, also a view helper | True when `return_to=support` and the current user is an admin. |
| `support_return_params` | concern, also a view helper | The params to pass on to the next step. Empty when `returning_to_support?` is false. Includes `back_to`. |
| `support_return_state` | concern | The flat values under `support_return`, as a symbol-keyed hash. Includes `back_to`. |
| `completion_path` | concern, also a view helper | `support_completion_path(support_return_state.except(:back_to))` when returning to Support, otherwise `publish_completion_path`. Raises `NotImplementedError` if the controller does not define the method. |
| `back_path` | concern, also a view helper | `url_from(support_return_state[:back_to])` when returning to Support and `back_to` is valid, otherwise `completion_path`. |
| `ReturnPaths::*` modules | `app/controllers/concerns/publish/return_paths/` | One per flow. Each defines `support_completion_path(state)` and `publish_completion_path`. |

The concern does not know about any model or route. Each flow supplies its own paths through a `ReturnPaths` module.

## Setting up a new flow

The example below sends a Support "widgets" tab into a Publish "add widget" flow. Replace the names with your own.

### 1. Write the return paths module

Create `app/controllers/concerns/publish/return_paths/widgets.rb`. It must define both methods. It does not define a back path. A module method gives one fixed page for each flow, but the Support Back page depends on the page that linked into Publish, and `back_to` gives that.

```ruby
# frozen_string_literal: true

module Publish
  module ReturnPaths
    module Widgets
    private

      # Where an admin goes when the flow succeeds. Also where Back and
      # Cancel go when the Support link has no back_to. `state` is the
      # hash the Support page put under support_return. Slice only the
      # keys the Support page understands.
      def support_completion_path(state)
        support_recruitment_cycle_provider_widgets_path(
          provider.recruitment_cycle_year,
          provider,
          **state.slice(:page),
        )
      end

      # Where a provider user goes when the flow succeeds, and on Cancel.
      def publish_completion_path
        publish_provider_recruitment_cycle_widgets_path(
          provider.provider_code,
          provider.recruitment_cycle_year,
        )
      end
    end
  end
end
```

`provider` comes from the including controller. If your flow has more than one controller (search, check, and so on), every one of them uses the same module.

### 2. Include the concern and the module in every Publish controller in the flow

```ruby
module Publish
  module Providers
    class WidgetsController < ApplicationController
      include ReturnToSupport
      include ReturnPaths::Widgets
      # ...
    end
  end
end
```

Do both. If you include only `ReturnToSupport`, `completion_path` and `back_path` raise `NotImplementedError`. The message names the controller and the missing method. The concern spec loads every controller and fails if one that includes `ReturnToSupport` does not define both methods, so CI finds the problem before a provider user does.

### 3. Link from the Support page

In the Support view, build the link with `publish_return_to_support_params`. Pass any state the completion path needs.

```erb
<%= govuk_button_link_to(
  "Add widget",
  new_publish_provider_recruitment_cycle_widget_path(
    @provider.provider_code,
    @provider.recruitment_cycle_year,
    **publish_return_to_support_params(page: params[:page].presence),
  ),
) %>
```

Blank values are dropped, so `params[:page].presence` is safe when there is no page.

If Back and Cancel must go to a different Support page from completion, also pass `back_to:` with the path of that page. See [`back_to`](#back_to).

### 4. Pass the params through every step

Every URL the admin can follow inside the flow must include `**support_return_params`. This means:

- links to the next step, back links between steps and change links
- form `url:` values (the params go in the query string, so `form_with` keeps them on submit)
- `redirect_to` between steps, including redirects for errors and guard conditions

```ruby
redirect_to check_publish_provider_recruitment_cycle_widgets_path(
  provider.provider_code,
  provider.recruitment_cycle_year,
  widget_id: @widget.id,
  **support_return_params,
)
```

```erb
<%= form_with(url: publish_provider_recruitment_cycle_widgets_path(**support_return_params), local: true) do |f| %>
```

If one URL leaves them out, the admin continues in the plain Publish flow from that step on, and ends on the Publish page.

### 5. End the flow

When the flow succeeds, redirect to `completion_path`.

```ruby
def create
  if @widget.save
    set_added_flash
    redirect_to completion_path
  else
    render :new, status: :unprocessable_content
  end
end
```

On the first page of the flow, use `back_path` for Back and Cancel. On later pages, use `completion_path` for Cancel.

```erb
<%= govuk_back_link_to(back_path) %>
<%= govuk_link_to("Cancel", back_path) %>
```

`back_path` and `completion_path` go to the same page when the Support link has no `back_to`. The add user, add school and add accredited provider flows use `completion_path` on their first page for this reason. Use `back_path` in new flows, so that a Support link with `back_to` works without a change to the flow.

If the flow removes or changes the page an admin can start from, make sure `support_completion_path` goes to a page that still exists after the change, such as the list.

If the Publish side needs a different Back target from `publish_completion_path`, write a helper for that action that uses `back_path` only when `returning_to_support?` is true. `user_delete_return_path` in `Publish::UsersController` does this: provider users go back to the Publish user page.

### 6. Set the flash for each side

The concern does not set a flash. The flash you set before `redirect_to completion_path` shows on whichever page the admin or user lands on. If the Support page needs a different message from the Publish page, branch on `returning_to_support?`. The accredited partnerships flow does this: Support shows the provider name in a `success_with_body` banner, and Publish shows a plain `success` message.

```ruby
def set_added_flash
  if returning_to_support?
    flash[:success_with_body] = {
      "title" => t(".added"),
      "body" => ERB::Util.html_escape(@widget.name),
    }
  else
    flash[:success] = t(".added")
  end
end
```

Escape the body. The flash banner renders `success_with_body` bodies with `html_safe`.

### 7. Remove the duplicate Support code

Delete the Support routes, actions, views, locale keys and components that the Publish flow replaces. The Support controller keeps only the list. It does not include `ReturnToSupport`.

### 8. Test it

- **System spec** in `spec/system/support/...`: start on the Support page, go through the Publish flow, check that you end on the Support page with the success banner and the list state you started with. Also check that Cancel goes back to the Support page you started on.
- **Publish system spec**: check that the plain Publish flow still ends on the Publish page. Admin specs that pass `return_to=support` do not test this side.
- **Request specs** only for cases you cannot do in a browser, such as a second submit of a form, or a `back_to` value that is not valid.

The concern itself is covered by `spec/controllers/concerns/publish/return_to_support_spec.rb`. That spec covers `back_path`, checks that completion never gets `back_to`, and checks that every controller that includes the concern defines both path methods. The remove user cases for `back_to` are in `spec/requests/publish/users_spec.rb`.

## Provider onboarding

The provider onboarding form uses the concern only for the redirect after Save. It does not need the full journey, because:

- Providers reach the form only from the link that Support sends them. They do not need to sign in, and they have no page in the service to go back to, so the form shows them no Back link.
- Admins reach the form only from the Support onboarding request page. The form shows admins a Back link to that page, hardcoded on `admin_user?`. It does not use `back_path`.
- The check answers and submitted pages do not pass `support_return_params`, because only Save on the form uses `completion_path`. Submit always goes to the submitted page. They show admins different content, hardcoded on `admin_user?`, like the form: check answers shows an extra row for the accredited provider number, and the submitted page shows a Back link to the Support request page.

The Change links on the Support request page use `publish_return_to_support_params`, and the form `url:` passes `**support_return_params`. After Save, `completion_path` sends an admin from a Change link back to the Support request page, with a flash that names the changed fields. Everyone else goes to check answers. The "View provider form" link on the Support request page has no return params, so an admin who uses it goes through check answers and Submit, like a provider.

`returning_to_support?` needs `current_user`. The form skips `authenticate`, but `load_user_session` still runs, so an admin's session is available.

## Design notes

**Why the state is in the URL and not in the session.** Session state removes the need to pass `**support_return_params` through every step. But two tabs with two Support journeys would overwrite each other's state, and state from an abandoned flow would stay in the session, so a later plain visit to the Publish flow could return to Support by mistake. A token per journey fixes this, but the token must then go through every step in the URL, which is the same work. A dropped URL param fails in a way you can see: the admin ends on Publish. Session state fails silently: the admin ends on the wrong page.

**Why `back_to` is checked with `url_from` and not signed.** A signed `back_to` (with `Rails.application.message_verifier`) cannot be changed. But the URLs become long and unreadable. Because `back_path` is used only in links and never in `redirect_to`, the `url_from` check is enough.

**Why `return_to=support` stays.** The presence of `back_to` could mark the journey as started from Support. The explicit flag keeps the admin check, and the promise that provider users never see this, in one place.

## Limitations

- **`support_return_params` is always empty on a Support page.** It reads `return_to` from the current request, and Support pages never get one. On Support pages, use `publish_return_to_support_params`. Do not include `ReturnToSupport` in a Support controller to make the method available.
- **One URL without `**support_return_params` breaks the return.** The concern cannot detect a dropped param. The flow continues as plain Publish and ends on the Publish page.
- **`url_from` accepts any path on the same host.** A changed `back_to` can send the admin to any page of the service, not only a Support page. This is safe only because `back_path` is used in links and not in redirects.
- **Only admins return to Support.** `returning_to_support?` checks `current_user.admin?`. A provider user who follows a link with `return_to=support` gets the plain Publish flow.
- **Only flat values pass through.** `support_return_state` drops hashes and arrays under `support_return`. You cannot carry a filter set such as `support_return[filters][]` to the completion path.
- **The Publish side has one completion path for each flow.** For provider users, `back_path` is the same as `completion_path`. An action that needs a different Publish Back target needs its own helper, such as `user_delete_return_path`.
- **`support_completion_path` decides which state is used.** The concern passes every flat key on, except `back_to`. Slice the keys your Support page understands, so a changed query string cannot add unexpected params to the Support URL.
- **`success_with_body` bodies are not escaped by the banner.** Escape user or provider data with `ERB::Util.html_escape` before you put it in the flash.
