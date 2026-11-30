require "csv"

class CSVFileValidator < ActiveModel::Validator
  REQUIRED_HEADERS = %w[content_base_path link_content_id link_title].freeze

  def validate(record)
    max_size = Rails.configuration.file_upload_limit
    if uploaded_file_size(record).to_i > max_size
      record.errors.add(:file, I18n.t("errors.csv_file_too_large", max_size: max_size / 1.megabyte))
      return
    end

    with_file(record) do |io|
      csv = CSV.new(io, headers: true)
      csv.each { |_| }
      unless (REQUIRED_HEADERS - Array(csv.headers)).empty?
        record.errors.add(:file, I18n.t("errors.csv_missing_headers"))
      end
    end
  rescue CSV::MalformedCSVError, Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
    record.errors.add(:file, I18n.t("errors.invalid_csv"))
  end

private

  def uploaded_file_size(record)
    attachable = record.attachment_changes["file"]&.attachable

    case attachable
    when ActiveStorage::Blob
      attachable.byte_size
    when Hash
      io = attachable[:io] || attachable["io"]
      io.size if io.respond_to?(:size)
    else
      attachable.size if attachable.respond_to?(:size)
    end || (record.file.blob.byte_size if record.file.attached?)
  end

  def with_file(record, &block)
    attachable = record.attachment_changes["file"]&.attachable
    io = if attachable.is_a?(ActiveStorage::Blob)
           attachable.open
         else
           case attachable
           when Hash
             attachable.fetch(:io) { attachable.fetch("io") }
           when ActionDispatch::Http::UploadedFile
             attachable.open
           when File
             attachable
           when Pathname
             attachable.open
           when Rack::Test::UploadedFile
             attachable.open
           else
             return record.file.open { |opened_io| with_rewound_io(opened_io, &block) }
           end
         end
    with_rewound_io(io, &block)
  end

  def with_rewound_io(io)
    io.rewind
    yield io
  ensure
    io.rewind
  end
end
