module TaggingCsvHelper
module_function

  def tagging_csv_fixture(extra_rows = [])
    [
      tagging_csv_row(content_base_path: "content_base_path", link_title: "link_title", link_content_id: "link_content_id", link_type: "link_type"),
      tagging_csv_row(content_base_path: "/content-1/", link_title: "Education", link_content_id: "education-content-id", link_type: "taxons"),
      tagging_csv_row(content_base_path: "/content-2/", link_title: "Early Years", link_content_id: "early-years-content-id", link_type: "taxons"),
    ].concat(extra_rows).join("\n")
  end

  def empty_tagging_csv(with_rows: [])
    [
      tagging_csv_row(content_base_path: "content_base_path", link_title: "link_title", link_content_id: "link_content_id", link_type: "link_type"),
    ].concat(with_rows).join("\n")
  end

  def tagging_csv_row(content_base_path:, link_title:, link_content_id:, link_type:)
    [content_base_path, link_title, link_content_id, link_type].join(",")
  end

  def parsed_tagging_csv
    CSV.parse(tagging_csv_fixture, headers: true)
  end

  def tagging_csv_content_items
    content_base_paths = parsed_tagging_csv.map { |row| row["content_base_path"] }.uniq
    content_base_paths.each_with_object({}) do |base_path, hash|
      fake_content_id = "#{base_path.delete('/')}-cid"
      hash[base_path] = fake_content_id
    end
  end

  def tagging_csv_content_items_with_draft
    items = tagging_csv_content_items
    items["/content-2/"] = nil
    items
  end

  def tagging_csv_upload(content = tagging_csv_fixture, filename: "tagging.csv")
    Rack::Test::UploadedFile.new(StringIO.new(content), "text/csv", original_filename: filename)
  end

  def with_tagging_csv_file(content = tagging_csv_fixture, filename: "tagging.csv")
    Dir.mktmpdir do |dir|
      path = File.join(dir, filename)
      File.write(path, content)
      yield path
    end
  end
end
