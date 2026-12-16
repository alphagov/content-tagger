RSpec.describe TaggingSpreadsheetUploadForm do
  include TaggingCsvHelper

  subject(:form) { described_class.new(file:, description: "My import", user_uid: "user-123") }

  let(:file) { tagging_csv_upload }

  describe "#save" do
    context "with a valid CSV file" do
      it "creates a tagging spreadsheet with the file's contents" do
        expect { form.save }.to change(BulkTagging::TaggingSpreadsheet, :count).by(1)

        tagging_spreadsheet = form.tagging_spreadsheet
        expect(tagging_spreadsheet.csv_file.download).to eq(tagging_csv_fixture)
        expect(tagging_spreadsheet.csv_file.filename.to_s).to eq("tagging.csv")
        expect(tagging_spreadsheet.description).to eq("My import")
        expect(tagging_spreadsheet.user_uid).to eq("user-123")
        expect(tagging_spreadsheet.state).to eq("uploaded")
      end

      it "returns true" do
        expect(form.save).to be(true)
      end
    end

    context "with a UTF-8 byte order mark at the start of the file" do
      let(:file) { tagging_csv_upload("\uFEFF#{tagging_csv_fixture}") }

      it "removes the byte order mark before storing the file" do
        expect(form.save).to be(true)

        expect(form.tagging_spreadsheet.csv_file.download.force_encoding(Encoding::UTF_8)).to eq(tagging_csv_fixture)
      end
    end

    context "with an upper case file extension" do
      let(:file) { tagging_csv_upload(filename: "TAGGING.CSV") }

      it "accepts the file" do
        expect(form.save).to be(true)
      end
    end

    shared_examples "an invalid upload" do
      it "does not create a tagging spreadsheet" do
        expect { form.save }.not_to change(BulkTagging::TaggingSpreadsheet, :count)
      end

      it "returns false" do
        expect(form.save).to be(false)
      end

      it "explains what is wrong with the file" do
        form.valid?

        expect(form.errors[:file]).to match([expected_error])
      end
    end

    context "without a file" do
      let(:file) { nil }
      let(:expected_error) { I18n.t("errors.csv_upload.missing") }

      it_behaves_like "an invalid upload"
    end

    context "with a file that is not a CSV" do
      let(:file) { tagging_csv_upload(filename: "tagging.xlsx") }
      let(:expected_error) { I18n.t("errors.csv_upload.not_csv") }

      it_behaves_like "an invalid upload"
    end

    context "with a file that is too large" do
      let(:expected_error) { I18n.t("errors.csv_upload.too_large", max_size: "10 Bytes") }

      before { stub_const("#{described_class}::MAX_FILE_SIZE", 10) }

      it_behaves_like "an invalid upload"
    end

    context "with a file that is not UTF-8 encoded" do
      let(:file) { tagging_csv_upload("content_base_path,link_title,link_content_id\n/a,Caf\xE9,id".b) }
      let(:expected_error) { I18n.t("errors.csv_upload.invalid_encoding") }

      it_behaves_like "an invalid upload"
    end

    context "with a file that is missing required headers" do
      let(:file) { tagging_csv_upload("content_base_path,link_title\n/a,Education") }
      let(:expected_error) { I18n.t("errors.csv_upload.missing_headers", headers: "link_content_id") }

      it_behaves_like "an invalid upload"
    end

    context "with an empty file" do
      let(:file) { tagging_csv_upload("") }
      let(:expected_error) do
        I18n.t("errors.csv_upload.missing_headers", headers: "content_base_path, link_title, link_content_id")
      end

      it_behaves_like "an invalid upload"
    end

    context "with a file that only has headers" do
      let(:file) { tagging_csv_upload(empty_tagging_csv) }
      let(:expected_error) { I18n.t("errors.csv_upload.no_rows") }

      it_behaves_like "an invalid upload"
    end

    context "with malformed CSV" do
      let(:file) { tagging_csv_upload("content_base_path,link_title,link_content_id\n\"/unclosed,Education,id") }
      let(:expected_error) { a_string_starting_with("The selected file could not be read as a CSV:") }

      it_behaves_like "an invalid upload"
    end
  end
end
