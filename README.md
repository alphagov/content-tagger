# Content Tagger

Content Tagger is the publishing application for the [Topic Taxonomy](https://docs.publishing.service.gov.uk/manual/taxonomy.html) on GOV.UK. It also provides some functionality for tagging content in bulk.

## Technical documentation

This is a Ruby on Rails app, and should follow [our Rails app conventions](https://docs.publishing.service.gov.uk/manual/conventions-for-rails-applications.html).

You can use the [GOV.UK Docker environment](https://github.com/alphagov/govuk-docker) to run the application and its tests with all the necessary dependencies. Follow [the usage instructions](https://github.com/alphagov/govuk-docker#usage) to get started.

**Use GOV.UK Docker to run any commands that follow.**

To run a command inside the current app's container, prefix it with `govuk-docker exec content-tagger-app`. For example, to run the Rails console:

```
govuk-docker exec content-tagger-app bundle exec rails console
```

### Running the test suite

```
govuk-docker exec content-tagger-app bundle exec rake
```

### Auto-fixing code style

```
govuk-docker exec content-tagger-app bundle exec rubocop -a
```

### Sidekiq

This service uses Sidekiq to process background jobs. You can run Sidekiq in the GOV.UK Docker environment with:

```bash
govuk-docker exec content-tagger-app bundle exec sidekiq -C config/sidekiq.yml
```

### Uploaded spreadsheets

Integration, staging and production use S3 for uploaded spreadsheets. Set
`ACTIVE_STORAGE_S3_BUCKET` to the environment's bucket name and `AWS_REGION` to its region for both the web and Sidekiq processes. The bucket must be
provisioned separately, and both processes need IAM permissions to read, write
and delete its objects. The AWS SDK uses its standard credential provider chain.

### Initial import progress

`TaggingSpreadsheetsController#show` supplies an `import_progress` local with
`status`, `processed_rows`, and `total_rows` keys. Reload the page to read the
latest persisted progress; no polling is required.

Status is `queued`, `running`, `completed`, or `failed`. Processed rows count
successfully saved tag mappings, including separate rows for the same base path.
Total rows is `nil` until the CSV has been parsed, and zero for a CSV with no
data rows. Partial counts are retained on failure; details are available in
`tagging_spreadsheet.error_message`. Historical imports have a `nil` status.

This tracks loading spreadsheet rows, not publishing tags. The existing
workflow state and publishing-progress locals are unchanged. Refreshing a
queued or running import leaves it intact; refreshing a finished import resets
its progress and queues a new run. Hard worker termination may leave a run marked
as running; automatic stale-job recovery is not provided.

## Further documentation

### User account types and access permissions

The Signon permissions system is used to define 4 roles.

 - Users with the `signin` permission have a basic level of read only
   access to some functionality.
 - Users with the `Tagathon participant` permission should have access
   to the Projects section of the application, but not much outside of
   that.
 - Users with the `Managing Editor` permission should be able to view
   the Topic Taxonomy, and move content between taxons.
 - Users with the `GDS Editor` have access to all functionality.

## Licence

[MIT License](LICENCE)
