module BulkTagging
  RSpec.describe TaggingSpreadsheet do
    describe "source validation" do
      let(:spreadsheet) { build(:tagging_spreadsheet, url: nil) }

      def attach_csv(record, content)
        record.file.attach(io: StringIO.new(content), filename: "tags.csv", content_type: "text/csv")
      end

      it "requires a URL or a file" do
        expect(spreadsheet).not_to be_valid
        expect(spreadsheet.errors[:url]).to include("can't be blank")
      end

      it "accepts a URL without a file" do
        expect(build(:tagging_spreadsheet)).to be_valid
      end

      it "accepts and persists a file without a URL" do
        content = "content_base_path,link_content_id,link_title"
        attach_csv(spreadsheet, content)

        expect { spreadsheet.save! }.not_to raise_error
        expect(spreadsheet.reload.url).to be_nil
        expect(spreadsheet).to be_valid
        expect(spreadsheet.file.download).to eq(content)
      end

      it "validates an uploaded file before it has been saved" do
        upload = Rack::Test::UploadedFile.new(
          Rails.root.join("public/example_spreadsheets/example_bulk_tag.csv"),
          "text/csv",
        )
        spreadsheet.file.attach(upload)

        expect(spreadsheet).to be_valid
      end

      it "rejects an uploaded file larger than the configured limit" do
        Tempfile.create(["oversized-tags", ".csv"]) do |file|
          file.truncate(Rails.configuration.file_upload_limit + 1)
          upload = Rack::Test::UploadedFile.new(file.path, "text/csv")
          spreadsheet.file.attach(upload)

          expect(spreadsheet).not_to be_valid
          expect(spreadsheet.errors[:file]).to include(
            I18n.t("errors.csv_file_too_large", max_size: Rails.configuration.file_upload_limit / 1.megabyte),
          )
        end
      end

      it "validates an existing blob attached by signed ID" do
        blob = ActiveStorage::Blob.create_and_upload!(
          io: StringIO.new("content_base_path,link_content_id,link_title\n"),
          filename: "tags.csv",
          content_type: "text/csv",
        )
        spreadsheet.file.attach(blob.signed_id)

        expect(spreadsheet).to be_valid
      end

      it "runs neither validator without a source" do
        validators = described_class.validators.grep(GoogleUrlValidator) +
          described_class.validators.grep(CSVFileValidator)
        validators.each { |validator| expect(validator).not_to receive(:validate) }

        spreadsheet.valid?
      end

      it "validates both sources when both are supplied" do
        spreadsheet.url = "https://invalid.com"
        attach_csv(spreadsheet, "wrong,headers\n")

        expect(spreadsheet).not_to be_valid
        expect(spreadsheet.errors[:url]).to be_present
        expect(spreadsheet.errors[:file]).to include(I18n.t("errors.csv_missing_headers"))
      end

      it "rejects malformed CSV" do
        attach_csv(spreadsheet, "content_id,taxon_id\n\"unclosed,taxon\n")

        expect(spreadsheet).not_to be_valid
        expect(spreadsheet.errors[:file]).to include(I18n.t("errors.invalid_csv"))
      end

      it "rejects a CSV without both required columns" do
        attach_csv(spreadsheet, "content_id\ncontent\n")

        expect(spreadsheet).not_to be_valid
        expect(spreadsheet.errors[:file]).to include(I18n.t("errors.csv_missing_headers"))
      end

      it "rejects an empty file" do
        attach_csv(spreadsheet, "")

        expect(spreadsheet).not_to be_valid
        expect(spreadsheet.errors[:file]).to include(I18n.t("errors.csv_missing_headers"))
      end

      it "does not run the URL validator for a blank URL" do
        spreadsheet.url = ""
        attach_csv(spreadsheet, "content_id,taxon_id,content_base_path,link_title,link_content_id\n")

        expect(spreadsheet).to be_valid
        expect(spreadsheet.errors[:url]).to be_empty
      end
    end

    describe "import progress" do
      it "leaves historical import status and total unknown" do
        expect(create(:tagging_spreadsheet).import_progress)
          .to eq(status: nil, processed_rows: 0, total_rows: nil)
      end

      %w[queued running completed failed].each do |status|
        it "accepts #{status} import status" do
          expect(build(:tagging_spreadsheet, import_status: status)).to be_valid
        end
      end

      it "rejects an unknown import status" do
        expect(build(:tagging_spreadsheet, import_status: "invalid")).not_to be_valid
      end

      it "requires a non-negative integer processed row count" do
        [nil, -1, 0.5].each do |count|
          expect(build(:tagging_spreadsheet, import_processed_rows: count)).not_to be_valid
        end
      end

      it "requires a non-negative integer total when known" do
        [-1, 0.5].each do |count|
          expect(build(:tagging_spreadsheet, import_total_rows: count)).not_to be_valid
        end
      end

      it "claims queued work only once" do
        spreadsheet = create(:tagging_spreadsheet, import_status: "queued")
        another_instance = described_class.find(spreadsheet.id)

        expect(spreadsheet.start_import!).to be(true)
        expect(another_instance.start_import!).to be(false)
        expect(another_instance.reload.import_status).to eq("running")
      end

      it "checks the persisted status before resetting a run" do
        spreadsheet = create(:tagging_spreadsheet, import_status: "completed")
        another_instance = described_class.find(spreadsheet.id)
        spreadsheet.update!(import_status: "queued")

        expect(another_instance.prepare_import!).to be(false)
        expect(another_instance.reload.import_status).to eq("queued")
      end
    end

    describe "#state" do
      it "can be in an imported state" do
        expect(build(:tagging_spreadsheet, state: :imported)).to be_valid
      end

      it "can be in a ready to import state" do
        expect(build(:tagging_spreadsheet, state: :ready_to_import)).to be_valid
      end

      it "can be in an error state" do
        expect(build(:tagging_spreadsheet, state: :errored)).to be_valid
      end

      it "can be in an uploaded state" do
        expect(build(:tagging_spreadsheet, state: :uploaded)).to be_valid
      end
    end

    describe "#mark_as_deleted" do
      it "updates the deleted_at date" do
        tagging_spreadsheet = build(:tagging_spreadsheet)
        expect(tagging_spreadsheet.deleted_at).to be_nil

        tagging_spreadsheet.mark_as_deleted
        expect(tagging_spreadsheet.deleted_at).not_to be_nil
      end
    end

    describe "#aggregated_tag_mappings" do
      let(:tagging_spreadsheet) do
        build(:tagging_spreadsheet).tap do |ts|
          ts.tag_mappings << build(:tag_mapping, content_base_path: "/a/path", link_content_id: "a-content-id-1", link_title: "Education")
          ts.tag_mappings << build(:tag_mapping, content_base_path: "/a/path", link_content_id: "a-content-id-2", link_title: "Early Years")
          ts.tag_mappings << build(:tag_mapping, content_base_path: "/b/path", link_content_id: "a-content-id-2", link_title: "Early Years")
          ts.save!
        end
      end

      it "returns an array of AggregatedTagMappings" do
        mappings = tagging_spreadsheet.aggregated_tag_mappings

        expect(mappings.class).to eql(Array)
        expect(mappings.first.class).to eql(AggregatedTagMapping)
      end

      it "returns the expected aggregated tag mappings" do
        mappings = tagging_spreadsheet.aggregated_tag_mappings

        expect(mappings.first.content_base_path).to eql("/a/path")
        expect(mappings.first.tag_mappings.count).to be(2)

        expect(mappings.last.content_base_path).to eql("/b/path")
        expect(mappings.last.tag_mappings.count).to be(1)
      end
    end
  end
end
