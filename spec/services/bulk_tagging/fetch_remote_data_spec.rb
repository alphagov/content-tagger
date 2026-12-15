module BulkTagging
  RSpec.describe FetchRemoteData do
    include GoogleSheetHelper

    describe ".call" do
      let(:url) { tagging_spreadsheet.url }
      let(:tagging_spreadsheet) { create(:tagging_spreadsheet) }

      context "with an attached file" do
        let(:tagging_spreadsheet) do
          build(:tagging_spreadsheet, url: nil).tap do |spreadsheet|
            csv = <<~CSV
              content_id,taxon_id,content_base_path,link_title,link_content_id
              content,taxon,/content-1/,Education,education-content-id
              content,taxon,/content-2/,Early Years,early-years-content-id
            CSV
            spreadsheet.file.attach(io: StringIO.new(csv), filename: "tags.csv", content_type: "text/csv")
            spreadsheet.save!
          end
        end

        it "creates tag mappings from the attached data without making an HTTP request" do
          expect(HTTParty).not_to receive(:get)

          expect(described_class.call(tagging_spreadsheet)).to be_empty
          expect(tagging_spreadsheet.tag_mappings.pluck(:content_base_path)).to eq(%w[/content-1/ /content-2/])
          expect(tagging_spreadsheet.reload.import_progress)
            .to eq(status: nil, processed_rows: 2, total_rows: 2)
        end

        it "reports a failure to read the attachment" do
          allow(tagging_spreadsheet.file).to receive(:download).and_raise(ActiveStorage::FileNotFoundError)
          expect(GovukError).to receive(:notify).with(instance_of(ActiveStorage::FileNotFoundError))

          expect(described_class.call(tagging_spreadsheet)).to include(/problem downloading the spreadsheet/i)
          expect(tagging_spreadsheet.tag_mappings).to be_empty
          expect(tagging_spreadsheet.reload.import_progress)
            .to eq(status: nil, processed_rows: 0, total_rows: nil)
        end

        it "prefers the URL when both sources are present" do
          tagging_spreadsheet.update!(url: google_sheet_url(key: "mykey", gid: "mygid"))
          stub_request(:get, tagging_spreadsheet.url).to_return(body: google_sheet_fixture, status: 200)
          expect(tagging_spreadsheet.file).not_to receive(:download)

          expect(described_class.call(tagging_spreadsheet)).to be_empty
          expect(tagging_spreadsheet.tag_mappings.count).to eq(2)
        end
      end

      context "with a valid response" do
        before do
          stub_request(:get, url).to_return(body: google_sheet_fixture, status: 200)
        end

        it "creates tag mappings based on the retrieved data" do
          described_class.call(tagging_spreadsheet)

          expect(TagMapping.all.map(&:content_base_path)).to eq(%w[/content-1/ /content-2/])
          expect(TagMapping.all.map(&:link_type)).to eq(%w[taxons taxons])
          expect(tagging_spreadsheet.reload.import_progress)
            .to eq(status: nil, processed_rows: 2, total_rows: 2)
        end

        it "persists intermediate progress before processing the next row" do
          snapshots = []
          allow(TagMapping).to receive(:create!).and_wrap_original do |original, **attributes|
            snapshots << TaggingSpreadsheet.find(tagging_spreadsheet.id).import_progress
            original.call(**attributes)
          end

          described_class.call(tagging_spreadsheet)

          expect(snapshots).to eq([
            { status: nil, processed_rows: 0, total_rows: 2 },
            { status: nil, processed_rows: 1, total_rows: 2 },
          ])
        end

        it "preserves the successful row count when a later row fails" do
          error = ActiveRecord::RecordInvalid.new
          saved_rows = 0
          allow(TagMapping).to receive(:create!).and_wrap_original do |original, **attributes|
            raise error if saved_rows == 1

            saved_rows += 1
            original.call(**attributes)
          end
          expect(GovukError).to receive(:notify).with(error)

          expect(described_class.call(tagging_spreadsheet)).to eq([error])

          expect(tagging_spreadsheet.reload.import_progress)
            .to eq(status: nil, processed_rows: 1, total_rows: 2)
          expect(tagging_spreadsheet.tag_mappings.count).to eq(1)
        end

        it "rolls back the mapping when persisting its progress fails" do
          error = ActiveRecord::StatementInvalid.new("Counter update failed")
          allow(tagging_spreadsheet).to receive(:increment!).with(:import_processed_rows).and_raise(error)
          expect(GovukError).to receive(:notify).with(error)

          expect(described_class.call(tagging_spreadsheet)).to eq([error])

          expect(tagging_spreadsheet.tag_mappings).to be_empty
          expect(tagging_spreadsheet.reload.import_processed_rows).to eq(0)
        end

        it "does not report a progress persistence failure as a download failure" do
          error = ActiveRecord::StatementInvalid.new("Total update failed")
          allow(tagging_spreadsheet).to receive(:update_columns).with(import_total_rows: 2).and_raise(error)
          expect(GovukError).to receive(:notify).with(error)

          expect(described_class.call(tagging_spreadsheet)).to eq([error])
          expect(tagging_spreadsheet.reload.import_total_rows).to be_nil
        end

        it "records a known zero total for a header-only CSV" do
          stub_request(:get, url).to_return(body: "content_base_path,link_title,link_content_id\n", status: 200)

          expect(described_class.call(tagging_spreadsheet)).to be_empty

          expect(tagging_spreadsheet.reload.import_progress)
            .to eq(status: nil, processed_rows: 0, total_rows: 0)
        end

        it "reports malformed CSV with an unknown total" do
          stub_request(:get, url).to_return(body: "content_base_path\n\"unclosed", status: 200)
          expect(GovukError).to receive(:notify).with(instance_of(CSV::MalformedCSVError))

          expect(described_class.call(tagging_spreadsheet)).to contain_exactly(instance_of(CSV::MalformedCSVError))

          expect(tagging_spreadsheet.reload.import_progress)
            .to eq(status: nil, processed_rows: 0, total_rows: nil)
          expect(tagging_spreadsheet.tag_mappings).to be_empty
        end

        it "handles superfluous whitespace when creating tag_mappings" do
          dodgy_spreadsheet_data = empty_google_sheet(
            with_rows: [
              google_sheet_row(
                content_base_path: "/content-1/  ",
                link_title: "  Education",
                link_content_id: "  education-content-id  ",
                link_type: " taxons",
              ),
            ],
          )
          stub_request(:get, url).to_return(body: dodgy_spreadsheet_data, status: 200)

          described_class.new(tagging_spreadsheet).call

          tag_mapping = TagMapping.first
          expect(tag_mapping.content_base_path).to eq "/content-1/"
          expect(tag_mapping.link_title).to eq "Education"
          expect(tag_mapping.link_content_id).to eq "education-content-id"
          expect(tag_mapping.link_type).to eq "taxons"
        end
      end

      context "with rows containing the same base path" do
        before do
          row_data = {
            content_base_path: "/content-1/",
            link_title: "Education",
            link_content_id: "education-content-id",
            link_type: "taxons",
          }
          google_sheet_data = empty_google_sheet(
            with_rows: [
              google_sheet_row(**row_data),
              google_sheet_row(**row_data),
            ],
          )

          stub_request(:get, url).to_return(body: google_sheet_data, status: 200)
        end

        it "saves each record per row" do
          described_class.call(tagging_spreadsheet)

          expect(TagMapping.count).to eq(2)
          expect(TagMapping.all.map(&:content_base_path)).to eq(%w[/content-1/ /content-1/])
          expect(tagging_spreadsheet.reload.import_processed_rows).to eq(2)
          expect(tagging_spreadsheet.import_total_rows).to eq(2)
        end
      end

      context "with an invalid response" do
        before do
          stub_request(:get, url).to_return(body: "<html>a long page</html>", status: 400)
        end

        it "does not create any taggings" do
          expect { described_class.call(tagging_spreadsheet) }
            .not_to(change(tagging_spreadsheet, :tag_mappings))
        end

        it "returns the error message" do
          expect(described_class.call(tagging_spreadsheet)).to include(
            /there is a problem downloading the spreadsheet/i,
          )
        end

        it "notifies GovukError of the error" do
          expect(GovukError).to receive(:notify)

          described_class.call(tagging_spreadsheet)
        end
      end
    end
  end
end
