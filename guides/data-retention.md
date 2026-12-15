# Data retention

When a retention policy deletes candidate data, or a candidate deletes their own Find account, it records what it removed in the `deleted_entity` table. Data & Insights read that record from the analytics copy, so they can remove the same rows from BigQuery.

The table matches Apply's `deleted_entities`, so Data & Insights handle every service the same way.

Only [deleting a candidate](#deleting-a-candidate) with `retention: true` writes to the table. Find's Your account page calls it that way when a candidate deletes their own account, and so does the [inactive candidates](#inactive-candidates) policy.

## The table

**Table:** `deleted_entity`
**Model:** [`app/models/deleted_entity.rb`](../app/models/deleted_entity.rb)

| Column | Type | Holds |
|---|---|---|
| `id` | bigint | Primary key |
| `entity_id` | bigint | The id of what the policy deleted |
| `entity_name` | string | Its table name, for example `candidate` |
| `deleted_records` | jsonb | Every row removed, as table name => array of ids |
| `created_at` | timestamp | When the entry was written, which is when the rows were deleted |
| `updated_at` | timestamp | Always equal to `created_at` |

Example `deleted_records` for a candidate with two saved courses:

```json
{"candidate": [123], "saved_course": [456, 457]}
```

Leave out a table with nothing deleted rather than giving it an empty list.

## Rules

- **Retention and self-deletion only.** A Support user deleting a record is not a retention deletion and does not belong here. A candidate deleting their own account does, because they were promised everything Find holds on them is deleted, BigQuery copies included.
- **Same transaction.** Write the entry in the transaction that deletes the rows, so a rolled-back deletion leaves no entry and a committed one always has one.
- **Identifiers only.** No personal data and no snapshot of what was deleted, so the table needs no sanitising and is fully streamed to analytics.
- **No foreign keys.** The rows it names are gone.
- **Append-only.** The model refuses updates, destroys, `delete`, `delete_all` and `update_all`. A scoped `where(...).delete_all`, `upsert` and raw SQL still get past it, so write entries with `create!` only. Agree a retention period with Data & Insights before adding any cleanup.

## Analytics

Every column is listed in [`config/analytics.yml`](../config/analytics.yml). dfe-analytics sends each new entry to BigQuery as an entity event wherever `send_request_data_to_bigquery` is on, and Airbyte replicates the table through the `deleted_entity` stream in [`terraform/aks/workspace_variables/airbyte_stream_config.json`](../terraform/aks/workspace_variables/airbyte_stream_config.json), with `incremental_append` sync. A new column needs both files.

## Inactive candidates

[`CandidateInactivityJob`](../app/jobs/candidate_inactivity_job.rb) runs daily at 04:00 in production and QA, behind the `candidate_inactivity_deletion` feature flag. It does nothing while `candidate_accounts` is off, because nobody could sign in to keep their account. A deletion that fails is reported with the candidate's id and retried the next day.

- **Warning.** A candidate who has not signed in for 3 years gets one email asking them to sign in within 4 weeks. `candidate.last_signed_in_at` holds the last sign-in and `candidate.inactivity_email_sent_at` when the email went. A candidate with no recorded sign-in counts from when they joined.
- **Keeping the account.** Signing in sets `last_signed_in_at` and clears `inactivity_email_sent_at`. There is no other way to keep it.
- **Deletion.** 4 weeks after the email, the job deletes the candidate with `retention: true` and sends the account deleted confirmation.
- **Backfill.** `last_signed_in_at` was backfilled from each candidate's latest session, session audit, saved course, recent search and email alert creation, or from when they joined if they have none of those. Email alert `updated_at` is left out, because sending a digest touches it.

## Deleting a candidate

[`Candidates::DeleteService`](../app/services/candidates/delete_service.rb) deletes a candidate and all their personal data in one transaction. Support's "Remove candidate" calls it with no options. A retention policy passes `retention: true`, which also writes the `deleted_entity` entry, and so does [`Find::Candidates::AccountsController#destroy`](../app/controllers/find/candidates/accounts_controller.rb) when a candidate deletes their own account. Without the entry Data & Insights could not purge the BigQuery copies of `audit` and `candidate_recent_search`, which send no `delete_entity` events.

- **Locked.** It locks the candidate row first. Find's sign-in locks the candidate too (`Candidate.lock_for_sign_in`), before updating their email and again before writing a session, so a sign-in racing a deletion either finishes first and has what it wrote deleted, or finds the candidate gone and fails. Tables with a foreign key to `candidate` wait on the same lock.
- **Repeatable.** Deleting a candidate who is already gone counts as done and writes no second entry.
- **No new audit.** It deletes the candidate's audits and destroys the candidate and their sessions without auditing, so no final copy of the email address or IP is written. Find writes audits for two models, `Candidate` and `Session`. A session's audits name the candidate only in `audited_changes` (`sessionable_type`, `sessionable_id`), because the session row is gone after sign-out, so they are matched there. Check this again if Find starts writing another audited model.
- **Jobs.** `EmailAlertMailerJob` takes ids and is discarded when the alert has gone. No job creates candidates. The account deleted confirmation takes the email address as a string, because the candidate is gone before the job runs.

### In the database

Each row is covered by [`delete_service_spec.rb`](../spec/services/candidates/delete_service_spec.rb), which also checks that courses, providers and other candidates are kept.

| Table | Links by | Personal data | On deletion |
|---|---|---|---|
| `candidate` | | Email address | Deleted |
| `saved_course` | `candidate_id` | Note | Deleted. The course is kept |
| `session` | `sessionable` | IP address, user agent, One Login id token | Deleted |
| `authentication` | `authenticable` | One Login subject | Deleted |
| `candidate_recent_search` | `find_candidate_id` | Location and filters | Deleted, discarded searches included |
| `candidate_email_alerts` | `candidate_id` | Location and filters | Deleted, unsubscribed alerts included |
| `audit` | `auditable`, or `audited_changes` for `Session` | Email address history, IP address | Deleted, signed-out sessions' audits included |
| `deleted_entity` | `entity_id` | None, ids only | Kept |

### Outside the database

The service does not reach these.

| Where | What | Owner | Follow-up |
|---|---|---|---|
| BigQuery entity events and Airbyte | Every table above, less the columns in `analytics_blocklist.yml`. Email address, session IP and One Login subject are hidden PII; `saved_course.note` and session user agent are not | Data & Insights | Remove what `deleted_entity` names. Support deletions arrive as `delete_entity` events, except from `audit`, which is deleted without callbacks, and `candidate_recent_search`, which sends no entity events at all |
| BigQuery web requests and custom events | Candidate id as `user_id`, query strings with search terms, note text in the `candidate_note_*` events | Data & Insights | Remove by `user_id` |
| GOV.UK Notify | Recipient address, email alert body, the inactivity warning and the account deleted confirmation | GOV.UK Notify | Notify's own retention |
| Application logs | Session id, IP, user agent, request parameters (`note` and `location` are not filtered), job arguments and mail recipients, so the account deleted confirmation's address | Infrastructure | Platform log retention |
| `solid_queue_jobs.arguments` | Analytics event payloads, `hidden_data` included, and the account deleted confirmation's recipient address | Find and Publish developers | Finished jobs clear after an hour. Failed jobs stay until discarded |
| Database backups | Everything | Infrastructure | 7-day blob backups ([`infrastructure.mmd`](infrastructure.mmd)). Azure point-in-time retention is not recorded here |
| Cookies | Search URL in `results_path`, Rails session for up to 2 weeks | The candidate's browser | None |

Sentry sets no user context and filters parameters, so it holds no candidate data by design.
