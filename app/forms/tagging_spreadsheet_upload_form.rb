require "csv"

class TaggingSpreadsheetUploadForm
  include ActiveModel::Model

  MAX_FILE_SIZE = 5.megabytes
  REQUIRED_HEADERS = %w[content_base_path link_title link_content_id].freeze
  BYTE_ORDER_MARK = "\uFEFF".freeze

  attr_accessor :file, :description, :user_uid
  attr_reader :tagging_spreadsheet

  validate :validate_file

  def save
    return false unless valid?

    @tagging_spreadsheet = BulkTagging::TaggingSpreadsheet.create!(
      csv_file: {
        io: StringIO.new(csv_content),
        filename: file.original_filename,
        content_type: "text/csv",
      },
      description:,
      user_uid:,
      state: "uploaded",
    )

    true
  end

private

  def validate_file
    return add_file_error("missing") if file.blank?
    return add_file_error("not_csv") unless csv_extension?
    return add_file_error("too_large", max_size: max_file_size_in_words) if file.size > MAX_FILE_SIZE
    return add_file_error("invalid_encoding") unless csv_content.valid_encoding?

    validate_csv_structure
  end

  def validate_csv_structure
    rows = CSV.parse(csv_content, headers: true)
    missing_headers = REQUIRED_HEADERS - Array(rows.headers).compact

    if missing_headers.any?
      add_file_error("missing_headers", headers: missing_headers.join(", "))
    elsif rows.empty?
      add_file_error("no_rows")
    end
  rescue CSV::MalformedCSVError => e
    add_file_error("malformed", message: e.message)
  end

  def csv_extension?
    file.respond_to?(:original_filename) &&
      File.extname(file.original_filename.to_s).casecmp?(".csv")
  end

  def csv_content
    @csv_content ||= begin
      content = file.read.to_s.dup.force_encoding(Encoding::UTF_8)
      file.rewind
      content.delete_prefix(BYTE_ORDER_MARK)
    end
  end

  def max_file_size_in_words
    ActiveSupport::NumberHelper.number_to_human_size(MAX_FILE_SIZE)
  end

  def add_file_error(key, **options)
    errors.add(:file, I18n.t("errors.csv_upload.#{key}", **options))
  end
end
