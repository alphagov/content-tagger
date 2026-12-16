module BulkTagging
  class TaggingSpreadsheet < ApplicationRecord
    has_one_attached :csv_file

    validates :csv_file, presence: true, on: :create
    validates(
      :state,
      presence: true,
      inclusion: { in: %w[uploaded errored ready_to_import imported] },
    )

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
  end
end
