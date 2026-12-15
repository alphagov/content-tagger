module BulkTagging
  class TaggingSpreadsheet < ApplicationRecord
    validates :url, presence: true, unless: -> { file.attached? }
    validates(
      :state,
      presence: true,
      inclusion: { in: %w[uploaded errored ready_to_import imported] },
    )
    validates_with GoogleUrlValidator, if: -> { url.present? }
    validates_with CSVFileValidator, if: -> { file.attached? }
    validates :import_status, inclusion: { in: %w[queued running completed failed] }, allow_nil: true
    validates :import_processed_rows, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :import_total_rows, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true

    has_one_attached :file

    has_many :tag_mappings, dependent: :destroy, as: :tagging_source
    has_one :added_by, class_name: "User", primary_key: :user_uid, foreign_key: :uid

    scope :newest_first, -> { order(created_at: :desc) }
    scope :active, -> { where(deleted_at: nil) }

    def delete_source_link?
      false
    end

    def aggregated_tag_mappings
      AggregatableTagMappings.new(tag_mappings).aggregated_tag_mappings
    end

    def mark_as_deleted
      update(deleted_at: Time.zone.now)
    end

    def error_count
      tag_mappings.errored.count
    end

    def import_progress
      {
        status: import_status,
        processed_rows: import_processed_rows,
        total_rows: import_total_rows,
      }
    end

    def prepare_import!
      with_lock do
        next false if %w[queued running].include?(import_status)

        tag_mappings.delete_all
        update!(
          state: "uploaded",
          error_message: nil,
          import_status: "queued",
          import_processed_rows: 0,
          import_total_rows: nil,
        )
        true
      end
    end

    def start_import!
      with_lock do
        next false unless import_status == "queued" || (import_status.nil? && state == "uploaded")

        update_columns(import_status: "running", touch: true)
        true
      end
    end

    def fail_import!(message)
      update_columns(state: "errored", import_status: "failed", error_message: message, touch: true)
    end
  end
end
