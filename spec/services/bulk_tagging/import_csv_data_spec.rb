module BulkTagging
  RSpec.describe ImportCsvData do
    include TaggingCsvHelper

    describe ".call" do
      let(:tagging_spreadsheet) do
        create(:tagging_spreadsheet, csv_file: { io: StringIO.new(csv_content), filename: "tagging.csv" })
      end
      let(:csv_content) { tagging_csv_fixture }

      context "with valid CSV content" do
        it "creates tag mappings based on the stored data" do
          described_class.call(tagging_spreadsheet)

          expect(TagMapping.all.map(&:content_base_path)).to eq(%w[/content-1/ /content-2/])
          expect(TagMapping.all.map(&:link_type)).to eq(%w[taxons taxons])
        end

        it "returns no errors" do
          expect(described_class.call(tagging_spreadsheet)).to be_empty
        end
      end

      context "with superfluous whitespace" do
        let(:csv_content) do
          empty_tagging_csv(
            with_rows: [
              tagging_csv_row(
                content_base_path: "/content-1/  ",
                link_title: "  Education",
                link_content_id: "  education-content-id  ",
                link_type: " taxons",
              ),
            ],
          )
        end

        it "strips the whitespace when creating tag mappings" do
          described_class.call(tagging_spreadsheet)

          tag_mapping = TagMapping.first
          expect(tag_mapping.content_base_path).to eq "/content-1/"
          expect(tag_mapping.link_title).to eq "Education"
          expect(tag_mapping.link_content_id).to eq "education-content-id"
          expect(tag_mapping.link_type).to eq "taxons"
        end
      end

      context "with rows containing the same base path" do
        let(:row_data) do
          {
            content_base_path: "/content-1/",
            link_title: "Education",
            link_content_id: "education-content-id",
            link_type: "taxons",
          }
        end
        let(:csv_content) do
          empty_tagging_csv(with_rows: [tagging_csv_row(**row_data), tagging_csv_row(**row_data)])
        end

        it "saves each record per row" do
          described_class.call(tagging_spreadsheet)

          expect(TagMapping.count).to eq(2)
          expect(TagMapping.all.map(&:content_base_path)).to eq(%w[/content-1/ /content-1/])
        end
      end

      context "with malformed CSV content" do
        let(:csv_content) { "content_base_path,link_title,link_content_id\n\"/unclosed,Education,id" }

        it "does not create any tag mappings" do
          expect { described_class.call(tagging_spreadsheet) }.not_to change(TagMapping, :count)
        end

        it "returns the parsing error" do
          expect(described_class.call(tagging_spreadsheet).first).to be_a(CSV::MalformedCSVError)
        end
      end

      context "with a legacy import that has no CSV file" do
        let(:tagging_spreadsheet) do
          build(:tagging_spreadsheet, csv_file: nil, url: "https://docs.google.com/spreadsheets/d/key/pub?gid=1&output=csv")
            .tap { |spreadsheet| spreadsheet.save!(validate: false) }
        end

        it "does not create any tag mappings" do
          expect { described_class.call(tagging_spreadsheet) }.not_to change(TagMapping, :count)
        end

        it "returns an error explaining that a CSV upload is needed" do
          expect(described_class.call(tagging_spreadsheet)).to eq([I18n.t("errors.missing_csv_file")])
        end
      end
    end
  end
end
