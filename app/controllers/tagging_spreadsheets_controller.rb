class TaggingSpreadsheetsController < ApplicationController
  before_action :ensure_user_can_administer_taxonomy!

  def index
    render :index, locals: { page: BulkTagging::IndexPage.new }
  end

  def new
    render :new, locals: { form: TaggingSpreadsheetUploadForm.new }
  end

  def create
    form = TaggingSpreadsheetUploadForm.new(tagging_spreadsheet_params.merge(user_uid: current_user.uid))

    if form.save
      InitialTaggingImport.perform_async(form.tagging_spreadsheet.id)
      redirect_to tagging_spreadsheet_path(form.tagging_spreadsheet), success: I18n.t("tag_import.import_created")
    else
      render :new, locals: { form: }, status: :unprocessable_content
    end
  end

  def show
    render :show,
           locals: {
             tagging_spreadsheet:,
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
    tagging_spreadsheet.tag_mappings.delete_all
    tagging_spreadsheet.update!(state: "uploaded")
    InitialTaggingImport.perform_async(tagging_spreadsheet.id)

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
    BulkTagging::TaggingSpreadsheet.find(params[:id] || params.fetch(:tagging_spreadsheet_id))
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
    params.fetch(:tagging_spreadsheet, {}).permit(:file, :description)
  end
end
