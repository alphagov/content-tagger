require_relative "../support/tagging_csv_helper"

FactoryBot.define do
  factory :tagging_spreadsheet, class: "BulkTagging::TaggingSpreadsheet" do
    csv_file do
      {
        io: StringIO.new(TaggingCsvHelper.tagging_csv_fixture),
        filename: "tagging.csv",
        content_type: "text/csv",
      }
    end
    user_uid { SecureRandom.uuid }
    state { "uploaded" }
  end
end
