# frozen_string_literal: true

require "uri"

# Public navigation only: all destinations must survive publication filtering.
module LearningEntryValidation
  FIELDS = %w[id title summary note read_label lab lab_label practice practice_label].freeze

  def self.validate!(site)
    data = site.data["learning_entries"]
    if data.nil?
      fail! if site.pages.any? { |page| page.data["ai_learning"] == true }
      return
    end
    fail! unless data.is_a?(Hash) && data.keys.sort == %w[entries schema_version] && data["schema_version"].is_a?(Integer) && data["schema_version"] == 1 &&
      data["entries"].is_a?(Array) && data["entries"].length == 4
    notes = site.collections.fetch("atlas_notes").docs
    destinations = site.pages.map(&:url) + notes.map(&:url)
    steps = Array(site.data["learning_paths"]).flat_map { |path| Array(path["steps"]).map { |step| step["id"] } }
    ids = []
    data["entries"].each do |entry|
      fail! unless entry.is_a?(Hash) && entry.keys.sort == FIELDS.sort && FIELDS.all? { |key| entry[key].is_a?(String) && !entry[key].strip.empty? && entry[key].length <= (key == "summary" ? 400 : 150) } &&
        entry["id"].match?(/\A[a-z][a-z0-9-]*\z/) && notes.any? { |note| note.data["slug"] == entry["note"] } && steps.include?(entry["practice"])
      ids << entry["id"]
      url = entry["lab"]
      fail! unless url.start_with?("/") && !url.start_with?("//") && !url.match?(/[[:cntrl:][:space:]]|\\|%2f|%5c|%2e/i)
      begin
        parsed = URI.parse(url)
        fail! if parsed.host || parsed.scheme || parsed.query || parsed.path.split("/").include?("..") || !destinations.include?(parsed.path) ||
          (parsed.fragment && !parsed.fragment.match?(/\A[a-z][a-z0-9-]*\z/))
      rescue URI::InvalidURIError
        fail!
      end
    end
    fail! unless ids.uniq == ids
  end

  def self.fail!
    raise Jekyll::Errors::FatalException, "Learning entries: require4 public navigation entries, published notes, actual destinations and permanent practice IDs; no private fields."
  end
end

Jekyll::Hooks.register :site, :post_read, priority: :low do |site|
  LearningEntryValidation.validate!(site)
end
