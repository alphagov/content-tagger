RSpec.feature "Tag CSV importer" do
  before do
    stub_const("SHEET_KEY", "THE-KEY-123")
    stub_const("SHEET_GID", "123456")
    Sidekiq::Testing.inline!
    @name = GDS::SSO.test_user.name
  end

  scenario "Importing tags" do
    when_i_provide_the_public_uri_of_this_spreadsheet
  end

  def when_i_provide_the_public_uri_of_this_spreadsheet
    visit new_tagging_spreadsheet_path
    expect(page).to have_text(I18n.t("tag_import.upload_sheet"))
    click_link I18n.t("tag_import.csv")
    expect(page).to have_text(/creating a csv file to upload/i)
  end
end
