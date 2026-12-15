# TODO: put this safely into BulkTagging module
class InitialTaggingImport
  include Sidekiq::Worker

  sidekiq_options retry: false

  def perform(tagging_spreadsheet_id)
    Rails.logger.info "InitialTaggingImport job pulled for tagging spreadsheet with ID: #{tagging_spreadsheet_id}"
    tagging_spreadsheet = BulkTagging::TaggingSpreadsheet.find(tagging_spreadsheet_id)
    return unless tagging_spreadsheet.start_import!

    import(tagging_spreadsheet)
  end

private

  def import(tagging_spreadsheet)
    errors = BulkTagging::FetchRemoteData.call(tagging_spreadsheet)

    if errors.any?
      tagging_spreadsheet.fail_import!(errors.join("\n"))
    else
      tagging_spreadsheet.update_columns(state: "ready_to_import", import_status: "completed", error_message: nil, touch: true)
    end
  rescue StandardError => e
    tagging_spreadsheet.fail_import!(e.message)
    GovukError.notify(e)
    raise
  end
end
