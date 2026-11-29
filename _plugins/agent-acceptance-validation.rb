# frozen_string_literal: true

# These are authored public developer cases, not a corpus or model benchmark.
module AgentAcceptanceValidation
  FIELDS = %w[id title group scenario decisions dispatches task fault reference why].freeze
  SCENARIOS = %w[distance batch failed-once repeat receipt forbidden].freeze

  def self.validate!(site)
    data = site.data["agent_acceptance"]
    if data.nil?
      fail! if site.pages.any? { |page| page.data["agent_acceptance"] == true }
      return
    end
    fail! unless data.is_a?(Hash) && data.keys.sort == %w[cases schema_version suite_id] && data["schema_version"].is_a?(Integer) && data["schema_version"] == 1 &&
      data["suite_id"] == "agent-acceptance-v1" && data["cases"].is_a?(Array) && data["cases"].length == 12
    ids = []
    data["cases"].each do |row|
      fail! unless row.is_a?(Hash) && row.keys.sort == FIELDS.sort && %w[id title why].all? { |key| row[key].is_a?(String) && !row[key].strip.empty? && row[key].length <= (key == "why" ? 400 : 100) } &&
        row["id"].length <= 40 && row["id"].match?(/\A[a-z][a-z0-9-]*\z/) && %w[normal guard fault].include?(row["group"]) &&
        SCENARIOS.include?(row["scenario"]) && %w[distance batch reject partial repeat coverage].include?(row["task"]) &&
        %w[none number claim receipt finish].include?(row["fault"]) && %w[accept reject].include?(row["reference"]) &&
        %w[decisions dispatches].all? { |key| row[key].is_a?(Integer) && (1..8).cover?(row[key]) }
      fail! unless (row["group"] == "fault") == (row["fault"] != "none")
      ids << row["id"]
    end
    fail! unless ids.uniq == ids && %w[normal guard fault].all? { |group| data["cases"].count { |row| row["group"] == group } == 4 }
  end

  def self.fail!
    raise Jekyll::Errors::FatalException, "Agent acceptance: require12 bounded public original cases in3 groups, explicit fault injection and authored reference; no private fields."
  end
end

Jekyll::Hooks.register :site, :post_read, priority: :low do |site|
  AgentAcceptanceValidation.validate!(site)
end
