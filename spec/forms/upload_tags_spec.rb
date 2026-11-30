require "tempfile"

RSpec.feature "Upload tags" do
  scenario "shows the available upload methods" do
    visit new_tagging_spreadsheet_path

    expect(page).to have_text(I18n.t("tag_import.upload_sheet"))
    expect(page).to have_link(I18n.t("tag_import.csv"), href: new_tagging_spreadsheet_path(workflow: "csv"))
    expect(page).to have_link(I18n.t("tag_import.google_csv"), href: new_tagging_spreadsheet_path(workflow: "google"))
  end

  scenario "shows the CSV upload form and guidance" do
    visit new_tagging_spreadsheet_path
    click_link I18n.t("tag_import.csv")

    expect(page).to have_css("h2", text: I18n.t("tag_import.csv"))
    expect(page).to have_css('input[type="file"][name="bulk_tagging_tagging_spreadsheet[file]"][accept="text/csv"]')
    expect(page).to have_field("bulk_tagging_tagging_spreadsheet[description]")
    expect(page).to have_button(I18n.t("tag_import.upload"))
    expect(page).to have_text("Creating a CSV file to upload")
    expect(page).not_to have_field("bulk_tagging_tagging_spreadsheet[url]")
  end

  scenario "shows the Google spreadsheet form and guidance" do
    visit new_tagging_spreadsheet_path
    click_link I18n.t("tag_import.google_csv")

    expect(page).to have_css("h2", text: I18n.t("tag_import.google_csv"))
    expect(page).to have_field("bulk_tagging_tagging_spreadsheet[url]", type: "text")
    expect(page).to have_field("bulk_tagging_tagging_spreadsheet[description]")
    expect(page).to have_button(I18n.t("tag_import.upload"))
    expect(page).to have_text("How to generate a Google Spreadsheet URL")
    expect(page).not_to have_css('input[type="file"][name="bulk_tagging_tagging_spreadsheet[file]"]')
  end

  scenario "rejects an uploaded file that is not a valid CSV" do
    visit new_tagging_spreadsheet_path
    click_link I18n.t("tag_import.csv")

    Tempfile.create(["not-a-csv", ".txt"]) do |file|
      file.write("This is not a CSV file")
      file.flush

      attach_file(I18n.t("tag_import.csv_file"), file.path)
      click_button I18n.t("tag_import.upload")
    end

    expect(page).to have_text(I18n.t("errors.csv_missing_headers"))
    expect(BulkTagging::TaggingSpreadsheet.count).to eq(0)
  end

  scenario "limits uploaded files to 200 MB" do
    expect(Rails.configuration.file_upload_limit).to eq(200.megabytes)
  end
end
