require "csv"

module BulkTagging
  class ImportCsvData
    attr_reader :tagging_spreadsheet
    attr_accessor :errors

    def self.call(tagging_spreadsheet)
      new(tagging_spreadsheet).call
    end

    def initialize(tagging_spreadsheet)
      @tagging_spreadsheet = tagging_spreadsheet
      @errors = []
    end

    def call
      return [missing_csv_file_error] unless tagging_spreadsheet.csv_file.attached?

      process_spreadsheet
      errors
    end

  private

    def process_spreadsheet
      parsed_data.each do |row|
        save_row(row)
      end
    rescue StandardError => e
      errors << e
    end

    def save_row(row)
      TagMapping.create!(
        tagging_source: tagging_spreadsheet,
        content_base_path: cast_and_strip(row["content_base_path"]),
        link_title: cast_and_strip(row["link_title"]),
        link_content_id: cast_and_strip(row["link_content_id"]),
        link_type: "taxons",
        state: "ready_to_tag",
      )
    end

    def cast_and_strip(string)
      String(string).strip
    end

    def parsed_data
      CSV.parse(csv_content, headers: true)
    end

    def csv_content
      tagging_spreadsheet.csv_file.download.dup.force_encoding(Encoding::UTF_8)
    end

    def missing_csv_file_error
      I18n.t("errors.missing_csv_file")
    end
  end
end
