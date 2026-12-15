RSpec.describe InitialTaggingImport do
  let(:spreadsheet) { create(:tagging_spreadsheet, import_status: "queued") }

  describe "#perform" do
    it "persists running status before loading data and completes the initial import" do
      expect(BulkTagging::FetchRemoteData).to receive(:call) do |record|
        expect(record.reload.import_status).to eq("running")
        []
      end

      described_class.new.perform(spreadsheet.id)

      expect(spreadsheet.reload.import_status).to eq("completed")
      expect(spreadsheet.state).to eq("ready_to_import")
    end

    it "records returned errors without losing partial progress" do
      spreadsheet.update!(import_processed_rows: 1, import_total_rows: 2)
      allow(BulkTagging::FetchRemoteData).to receive(:call).and_return(["Invalid row"])

      described_class.new.perform(spreadsheet.id)

      expect(spreadsheet.reload.import_progress).to eq(status: "failed", processed_rows: 1, total_rows: 2)
      expect(spreadsheet.state).to eq("errored")
      expect(spreadsheet.error_message).to eq("Invalid row")
    end

    it "records and reports unexpected failures before re-raising" do
      error = RuntimeError.new("Unexpected failure")
      allow(BulkTagging::FetchRemoteData).to receive(:call).and_raise(error)
      expect(GovukError).to receive(:notify).with(error)

      expect { described_class.new.perform(spreadsheet.id) }.to raise_error(error)

      expect(spreadsheet.reload.import_status).to eq("failed")
      expect(spreadsheet.error_message).to eq("Unexpected failure")
    end

    it "accepts legacy queued jobs without import metadata" do
      spreadsheet.update!(import_status: nil)
      allow(BulkTagging::FetchRemoteData).to receive(:call).and_return([])

      described_class.new.perform(spreadsheet.id)

      expect(spreadsheet.reload.import_status).to eq("completed")
    end

    %w[running completed failed].each do |status|
      it "ignores duplicate deliveries for a #{status} import" do
        spreadsheet.update!(import_status: status)
        expect(BulkTagging::FetchRemoteData).not_to receive(:call)

        described_class.new.perform(spreadsheet.id)

        expect(spreadsheet.reload.import_status).to eq(status)
      end
    end

    it "does not rerun historical completed imports" do
      spreadsheet.update!(import_status: nil, state: "ready_to_import")
      expect(BulkTagging::FetchRemoteData).not_to receive(:call)

      described_class.new.perform(spreadsheet.id)
    end

    it "persists attachment download failures without revalidating the missing file" do
      spreadsheet.update!(url: nil, file: {
        io: StringIO.new("content_base_path,link_title,link_content_id\n"),
        filename: "tags.csv",
        content_type: "text/csv",
      })
      spreadsheet.file.blob.service.delete(spreadsheet.file.blob.key)
      expect(GovukError).to receive(:notify).with(instance_of(ActiveStorage::FileNotFoundError))

      described_class.new.perform(spreadsheet.id)

      expect(spreadsheet.reload.import_progress).to eq(status: "failed", processed_rows: 0, total_rows: nil)
      expect(spreadsheet.error_message).to match(/problem downloading the spreadsheet/i)
    end
  end
end
