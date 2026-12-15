class TaggingSpreadsheetsController < ApplicationController
  before_action :ensure_user_can_administer_taxonomy!

  def index
    render :index, locals: { page: BulkTagging::IndexPage.new }
  end

  def new
    render :new, locals: { tagging_spreadsheet: BulkTagging::TaggingSpreadsheet.new }
  end

  def create
    tagging_spreadsheet = BulkTagging::TaggingSpreadsheet.new(tagging_spreadsheet_params)
    tagging_spreadsheet.user_uid = current_user.uid
    tagging_spreadsheet.state = "uploaded"
    tagging_spreadsheet.import_status = "queued"

    if tagging_spreadsheet.valid?
      tagging_spreadsheet.save!
      enqueue_import(tagging_spreadsheet)
      redirect_to tagging_spreadsheet_path(tagging_spreadsheet), success: I18n.t("tag_import.import_created")
    else
      Rails.logger.error "Tagging spreadsheet validation failed: #{tagging_spreadsheet.errors.full_messages.join(', ')}"
      flash[:error] = tagging_spreadsheet.errors.full_messages.join(", ")
      render :new, locals: { tagging_spreadsheet: }
    end
  end

  def show
    render :show,
           locals: {
             tagging_spreadsheet:,
             import_progress: tagging_spreadsheet.import_progress,
             aggregated_tag_mappings: presented_aggregated_tag_mappings,
             completed_tag_mappings: aggregated_tag_mappings.count(&:completed?),
             total_tag_mappings: aggregated_tag_mappings.count,
             progress_path: tagging_spreadsheet_progress_path(tagging_spreadsheet),
           }
  end

  def progress
    render partial: "tag_update_progress_bar",
           formats: :html,
           locals: {
             tag_mappings: aggregated_tag_mappings,
             completed_tag_mappings: aggregated_tag_mappings.count(&:completed?),
             total_tag_mappings: aggregated_tag_mappings.count,
             progress_path: tagging_spreadsheet_progress_path(tagging_spreadsheet),
           }
  end

  def refetch
    unless tagging_spreadsheet.prepare_import!
      redirect_to tagging_spreadsheet_path(tagging_spreadsheet), notice: I18n.t("tag_import.import_in_progress")
      return
    end

    enqueue_import(tagging_spreadsheet)

    redirect_to tagging_spreadsheet_path(tagging_spreadsheet), success: I18n.t("tag_import.import_refetched")
  end

  def publish_tags
    BulkTagging::QueueLinksForPublishing.call(tagging_spreadsheet, user: current_user)

    redirect_to tagging_spreadsheet_path(tagging_spreadsheet)
  end

  def destroy
    tagging_spreadsheet.mark_as_deleted
    redirect_to tagging_spreadsheets_path, success: I18n.t("tag_import.import_removed")
  end

private

  def tagging_spreadsheet
    @tagging_spreadsheet ||= BulkTagging::TaggingSpreadsheet.find(params[:id] || params.fetch(:tagging_spreadsheet_id))
  end

  def enqueue_import(spreadsheet)
    InitialTaggingImport.perform_async(spreadsheet.id) || raise("Initial tagging import was not enqueued")
  rescue StandardError => e
    spreadsheet.fail_import!(e.message)
    raise
  end

  def tag_mappings
    tagging_spreadsheet.tag_mappings
      .by_state
      .by_content_base_path
      .by_link_title
  end

  def aggregated_tag_mappings
    tagging_spreadsheet.aggregated_tag_mappings
  end

  def presented_aggregated_tag_mappings
    aggregated_tag_mappings.map do |aggregated_tag_mapping|
      BulkTagging::AggregatedTagMappingPresenter.new(aggregated_tag_mapping)
    end
  end

  def tagging_spreadsheet_params
    params.require(:bulk_tagging_tagging_spreadsheet).permit(:url, :file, :description)
  end
end
