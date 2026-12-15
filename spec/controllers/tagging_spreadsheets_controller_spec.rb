RSpec.describe TaggingSpreadsheetsController do
  let(:spreadsheet) { create(:tagging_spreadsheet) }

  before do
    allow(InitialTaggingImport).to receive(:perform_async).and_return("job-id")
  end

  describe "#show" do
    render_views

    it "exposes persisted initial import progress separately from publishing progress" do
      spreadsheet.update!(import_status: "running", import_processed_rows: 1, import_total_rows: 3)

      expect(controller).to receive(:render).with(
        :show,
        locals: hash_including(
          tagging_spreadsheet: spreadsheet,
          import_progress: { status: "running", processed_rows: 1, total_rows: 3 },
          completed_tag_mappings: 0,
          total_tag_mappings: 0,
        ),
      ).and_call_original

      get :show, params: { id: spreadsheet.id }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Import in progress", "1 of 3 rows processed")
      expect(response.body).to include('<progress max="3" value="1"')
    end

    it "reads fresh progress on the next request" do
      get :show, params: { id: spreadsheet.id }
      spreadsheet.update!(import_status: "completed", import_processed_rows: 3, import_total_rows: 3)

      expect(controller).to receive(:render).with(
        :show,
        locals: hash_including(import_progress: { status: "completed", processed_rows: 3, total_rows: 3 }),
      ).and_call_original

      get :show, params: { id: spreadsheet.id }
    end
  end

  describe "#create" do
    it "persists queued progress before enqueueing the worker" do
      expect(InitialTaggingImport).to receive(:perform_async) do |id|
        expect(BulkTagging::TaggingSpreadsheet.find(id).import_progress)
          .to eq(status: "queued", processed_rows: 0, total_rows: nil)
        "job-id"
      end

      post :create, params: { bulk_tagging_tagging_spreadsheet: { url: spreadsheet.url } }

      expect(response).to redirect_to(tagging_spreadsheet_path(BulkTagging::TaggingSpreadsheet.last))
    end

    it "records enqueue failures and re-raises them" do
      allow(InitialTaggingImport).to receive(:perform_async).and_raise("Queue unavailable")

      expect {
        post :create, params: { bulk_tagging_tagging_spreadsheet: { url: spreadsheet.url } }
      }.to raise_error("Queue unavailable")

      record = BulkTagging::TaggingSpreadsheet.last
      expect(record.import_status).to eq("failed")
      expect(record.error_message).to eq("Queue unavailable")
    end

    it "does not report success when enqueueing is rejected" do
      allow(InitialTaggingImport).to receive(:perform_async).and_return(nil)

      expect {
        post :create, params: { bulk_tagging_tagging_spreadsheet: { url: spreadsheet.url } }
      }.to raise_error("Initial tagging import was not enqueued")

      expect(BulkTagging::TaggingSpreadsheet.last.import_status).to eq("failed")
    end
  end

  describe "#refetch" do
    it "resets finished progress and stale errors before queueing fresh work" do
      spreadsheet.update!(import_status: "failed", import_processed_rows: 1, import_total_rows: 3, error_message: "Old error")
      create(:tag_mapping, tagging_source: spreadsheet)
      expect(InitialTaggingImport).to receive(:perform_async).with(spreadsheet.id) do
        expect(spreadsheet.reload.import_progress).to eq(status: "queued", processed_rows: 0, total_rows: nil)
        expect(spreadsheet.error_message).to be_nil
        expect(spreadsheet.tag_mappings).to be_empty
        "job-id"
      end

      post :refetch, params: { tagging_spreadsheet_id: spreadsheet.id }

      expect(response).to redirect_to(tagging_spreadsheet_path(spreadsheet))
      expect(spreadsheet.reload.state).to eq("uploaded")
    end

    %w[queued running].each do |status|
      it "keeps a #{status} run intact and displays a notice" do
        spreadsheet.update!(import_status: status, import_processed_rows: 1, import_total_rows: 3)
        mapping = create(:tag_mapping, tagging_source: spreadsheet)
        expect(InitialTaggingImport).not_to receive(:perform_async)

        post :refetch, params: { tagging_spreadsheet_id: spreadsheet.id }

        expect(response).to redirect_to(tagging_spreadsheet_path(spreadsheet))
        expect(flash[:notice]).to eq(I18n.t("tag_import.import_in_progress"))
        expect(spreadsheet.reload.import_progress).to eq(status:, processed_rows: 1, total_rows: 3)
        expect(spreadsheet.tag_mappings).to contain_exactly(mapping)
      end
    end

    it "records enqueue failures after resetting progress" do
      allow(InitialTaggingImport).to receive(:perform_async).and_raise("Queue unavailable")

      expect {
        post :refetch, params: { tagging_spreadsheet_id: spreadsheet.id }
      }.to raise_error("Queue unavailable")

      expect(spreadsheet.reload.import_status).to eq("failed")
    end
  end
end
