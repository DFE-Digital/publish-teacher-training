# Data retention

When a retention policy deletes candidate data, it records what it removed in the `deleted_entity` table. Data & Insights read that record from the analytics copy, so they can remove the same rows from BigQuery.

The table matches Apply's `deleted_entities`, so Data & Insights handle every service the same way.

Nothing writes to the table yet. Retention policies and the jobs that apply them come later.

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

- **Retention only.** A Support user deleting a record is not a retention deletion and does not belong here.
- **Same transaction.** Write the entry in the transaction that deletes the rows, so a rolled-back deletion leaves no entry and a committed one always has one.
- **Identifiers only.** No personal data and no snapshot of what was deleted, so the table needs no sanitising and is fully streamed to analytics.
- **No foreign keys.** The rows it names are gone.
- **Append-only.** The model refuses updates, destroys, `delete`, `delete_all` and `update_all`. A scoped `where(...).delete_all`, `upsert` and raw SQL still get past it, so write entries with `create!` only. Agree a retention period with Data & Insights before adding any cleanup.

## Analytics

Every column is listed in [`config/analytics.yml`](../config/analytics.yml). dfe-analytics sends each new entry to BigQuery as an entity event wherever `send_request_data_to_bigquery` is on, and Airbyte replicates the table through the `deleted_entity` stream in [`terraform/aks/workspace_variables/airbyte_stream_config.json`](../terraform/aks/workspace_variables/airbyte_stream_config.json), with `incremental_append` sync. A new column needs both files.
