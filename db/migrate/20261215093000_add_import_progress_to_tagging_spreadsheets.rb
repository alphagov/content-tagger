class AddImportProgressToTaggingSpreadsheets < ActiveRecord::Migration[8.1]
  def change
    change_table :tagging_spreadsheets, bulk: true do |t|
      t.string :import_status
      t.integer :import_processed_rows, null: false, default: 0
      t.integer :import_total_rows
    end
  end
end
