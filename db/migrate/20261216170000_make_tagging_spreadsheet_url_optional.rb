class MakeTaggingSpreadsheetUrlOptional < ActiveRecord::Migration[8.1]
  def change
    change_column_null :tagging_spreadsheets, :url, true
  end
end
