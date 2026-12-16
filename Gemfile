source "https://rubygems.org"

gem "rails", "8.1.4.1"

gem "aws-sdk-s3", require: false
gem "bootsnap", require: false
gem "bootstrap-kaminari-views"
gem "dartsass-rails"
gem "erb_lint", require: false
gem "flipflop"
gem "govuk_app_config", "~> 10.2.0"
gem "hashdiff"
gem "jquery-ui-rails"
gem "kaminari"
gem "pg"
gem "prometheus-client"
gem "rack-proxy"
gem "select2-rails", "< 5" # There are unresolved visual and HTML changes with select2-rails 4
gem "sentry-sidekiq"
gem "simple_form"
gem "sprockets-rails"
gem "terser"

gem "gds-api-adapters"
gem "gds-sso"
gem "govuk_admin_template"
gem "govuk_publishing_components"
gem "govuk_sidekiq"
gem "plek"

group :development, :test do
  gem "awesome_print"
  gem "factory_bot_rails"
  gem "govuk_schemas"
  gem "pry-byebug"
  gem "rails-controller-testing"
  gem "rspec-rails"
  gem "rubocop-govuk", require: false
  gem "simplecov", require: false
end

group :development do
  gem "better_errors"
  gem "web-console"
end

group :test do
  gem "fakefs", require: "fakefs/safe"
  gem "govuk_test"
  gem "webmock"
end

gem "httparty", "~> 0.25.1"
