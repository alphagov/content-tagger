module ApplicationHelper
  def state_label_for(label_type:, title:)
    css_class = ["label", label_type].join(" ")

    tag.span class: css_class do
      title
    end
  end

  def expanded_link_label(expanded_link)
    label_type = expanded_link.state == "draft" ? "warning" : "success"

    state_label_for(
      label_type: "label-#{label_type}",
      title: expanded_link.state,
    )
  end

  def time_tag_for(date)
    data_attributes = {
      'toggle': "tooltip",
      'original-title': date,
    }

    tag.time data: data_attributes do
      distance_of_time_in_words_to_now(date)
    end
  end

  def safe_href(url)
    return "#" if url.blank?

    uri = URI.parse(url.to_s.strip)
    %w[http https].include?(uri.scheme) ? uri.to_s : "#"
  rescue URI::InvalidURIError
    "#"
  end

  def service_navigation_items
    items = []

    if user_can_administer_taxonomy?
      items += [
        service_navigation_item("tagging_content", lookup_taggings_path, %w[taggings]),
        service_navigation_item("bulk_tag", new_bulk_tag_path, %w[bulk_tags tag_migrations tagging_spreadsheets]),
        service_navigation_item("taxons", taxons_path, %w[taxons taxon_migrations branches]),
        service_navigation_item("tagging_history", tagging_history_index_path, %w[tagging_history]),
        service_navigation_item("taxonomy_health", taxonomy_health_warnings_path, %w[health_warnings]),
      ]
    end

    if user_can_access_tagathon_tools?
      items << service_navigation_item("projects", projects_path, %w[projects project_content_items])
    end

    items
  end

private

  def service_navigation_item(key, href, active_controllers)
    {
      text: t("navigation.#{key}"),
      href:,
      active: active_navigation_item.in?(active_controllers),
    }
  end
end
