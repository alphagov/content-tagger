require "open3"
require "rbconfig"

RSpec.describe "Production Active Storage configuration" do
  it "uses the configured S3 bucket for uploads and downloads" do
    environment = {
      "RAILS_ENV" => "production",
      "DATABASE_URL" => "postgresql://localhost/content-tagger-test",
      "SECRET_KEY_BASE" => "local-test-secret-key-base",
      "GOVUK_WEBSITE_ROOT" => "https://www.test.gov.uk",
      "ACTIVE_STORAGE_S3_BUCKET" => "content-tagger-test-bucket",
      "AWS_REGION" => "eu-west-2",
      "AWS_ACCESS_KEY_ID" => "test",
      "AWS_SECRET_ACCESS_KEY" => "test",
    }
    script = <<~RUBY
      service = ActiveStorage::Blob.service
      abort "Wrong storage service" unless service.is_a?(ActiveStorage::Service::S3Service)
      abort "Wrong bucket" unless service.bucket.name == "content-tagger-test-bucket"
      abort "Wrong region" unless service.client.client.config.region == "eu-west-2"

      Aws.config.update(stub_responses: true)
      service = ActiveStorage::Service.configure(Rails.configuration.active_storage.service, Rails.configuration.active_storage.service_configurations)
      service.client.client.stub_responses(:get_object, body: "spreadsheet")
      service.upload("test-key", StringIO.new("spreadsheet"))
      abort "Wrong download" unless service.download("test-key") == "spreadsheet"

      requests = service.client.client.api_requests
      abort "Missing S3 requests" unless requests.map { |request| request[:operation_name] } == %i[put_object get_object]
      abort "Wrong request bucket" unless requests.all? { |request| request[:params][:bucket] == "content-tagger-test-bucket" }
    RUBY

    output, status = Open3.capture2e(environment, RbConfig.ruby, "bin/rails", "runner", "-e", "production", script)
    expect(status.success?).to be(true), output
  end
end
