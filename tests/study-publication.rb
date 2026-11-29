# frozen_string_literal: true

# Real Jekyll read/generate/render/cleanup/write fixtures. This runner uses Ruby's
# standard library only; Minitest is not a dependency of the existing build.
require "fileutils"
require "tmpdir"
require "yaml"
require "json"
require "jekyll"
require_relative "../_plugins/atlas-note-publication"
require_relative "../_plugins/learning-path-validation"
require_relative "../_plugins/observatory-validation"
require_relative "../_plugins/site-search-index"
require_relative "../_plugins/evaluation-data-validation"
require_relative "../_plugins/spatial-data-validation"
require_relative "../_plugins/practice-prompt-validation"
require_relative "../_plugins/knowledge-connections"
require_relative "../_plugins/retrieval-data-validation"
require_relative "../_plugins/gradient-data-validation"
require_relative "../_plugins/vector-data-validation"
require_relative "../_plugins/ai-foundations-validation"
require_relative "../_plugins/learning-entry-validation"
require_relative "../_plugins/agent-acceptance-validation"

# A generator runs after :site/:post_read, just as an index/sitemap generator
# would. Its written output must never receive filtered research documents.
class StudyPublicationFixtureSitemap < Jekyll::Generator
  safe true
  priority :lowest

  def generate(site)
    return unless site.config["study_publication_fixture"]

    page = Jekyll::PageWithoutAFile.new(site, site.source, "", "fixture-sitemap.txt")
    page.data["layout"] = nil
    page.content = site.collections.fetch("atlas_notes").docs.map(&:url).join("\n")
    site.pages << page
  end
end

class StudyPublicationChecks
  def initialize
    @assertions = 0
    @cases = 0
    @failures = []
  end

  def check(name)
    @cases += 1
    yield
    puts "PASS #{name}"
  rescue StandardError => error
    @failures << name
    warn "FAIL #{name}: #{error.class}: #{error.message}"
    warn error.backtrace.first(5).join("\n")
  end

  def assert(condition, message)
    @assertions += 1
    raise message unless condition
  end

  def source_checked(overrides = {})
    {
      "kind" => "research", "review_status" => "source_checked",
      "source_repo" => "https://github.com/example/research-fixture",
      "source_commit" => "a" * 40, "analyzed_at" => "2026-11-03",
      "reviewed_at" => "2026-11-04", "ai_assisted" => true,
      "sources" => [{ "title" => "Synthetic source fixture",
                      "url" => "https://example.test/source" }]
    }.merge(overrides)
  end

  def with_fixture
    Dir.mktmpdir("atlas-study-publication-") do |root|
      source = File.join(root, "source")
      destination = File.join(root, "output")
      FileUtils.mkdir_p(File.join(source, "_atlas_notes"))
      FileUtils.mkdir_p(File.join(source, "_layouts"))
      File.write(File.join(source, "_layouts", "note.html"),
                 "<!doctype html><title>{{ page.title }}</title><h1>{{ page.title }}</h1>{{ content }}")
      File.write(File.join(source, "index.html"), <<~LIQUID)
        ---
        ---
        <!doctype html><title>Publication fixture</title>
        {% for note in site.atlas_notes %}<a href="{{ note.url | relative_url }}">{{ note.title }}</a>{% endfor %}
        {% assign preview = site.atlas_notes | where: 'slug', 'pending' | first %}
        {% if preview %}<aside id="pending-preview">{{ preview.title }}</aside>{% endif %}
        {% assign checked = site.atlas_notes | where: 'slug', 'checked' | first %}
        {% if checked %}<aside id="checked-preview">{{ checked.title }}</aside>{% endif %}
      LIQUID
      yield source, destination
    end
  end

  def note(source, slug, extra = {})
    data = {
      "layout" => "note", "title" => "Fixture #{slug}", "slug" => slug,
      "date" => "2026-11-04", "category" => "Synthetic fixtures", "summary" => "Synthetic public summary"
    }.merge(extra)
    yaml = YAML.dump(data).sub(/\A---\s*\n/, "")
    File.write(File.join(source, "_atlas_notes", "#{slug}.md"),
               "---\n#{yaml}---\n\nContent marker: #{slug}.\n")
  end

  def build(source, destination, unpublished: false, kramdown: nil, exclude: nil)
    config = Jekyll.configuration(
      "config" => [], "source" => source, "destination" => destination,
      "plugins" => [], "plugins_dir" => [], "theme" => nil,
      "collections" => { "atlas_notes" => { "output" => true,
                                              "permalink" => "/knowledge/:name/" } },
      "baseurl" => "/Brook-ZzQq.github.io", "url" => "https://example.test",
      "unpublished" => unpublished, "quiet" => true, "incremental" => false,
      "study_publication_fixture" => true
    )
    config["kramdown"] = kramdown if kramdown
    config["exclude"] = exclude unless exclude.nil?
    Jekyll::Site.new(config).tap(&:process)
  end

  def foundations_fixture(source)
    data = YAML.safe_load(File.read(File.expand_path("../_data/ai_foundations.yml", __dir__)))
    data["groups"].flat_map { |g| g["topics"] }.flat_map { |t| t["notes"] }.uniq.each { |slug| note(source, slug) }
    labs = data["groups"].flat_map { |g| g["topics"] }.filter_map { |t| t["lab"] }.uniq
    labs.each_with_index do |url, index|
      File.write(File.join(source, "lab-#{index}.html"), "---\npermalink: #{url}\n---\n<p>Original fixture lab</p>")
    end
    File.write(File.join(source, "_layouts", "atlas.html"), "<!doctype html><title>{{ page.title }}</title><main>{{ content }}</main>")
    FileUtils.cp(File.expand_path("../study/ai-foundations.html", __dir__), File.join(source, "foundations.html"))
    FileUtils.mkdir_p(File.join(source, "_data"))
    File.write(File.join(source, "_data", "ai_foundations.yml"), YAML.dump(data))
    data
  end

  def page_path(destination, slug)
    File.join(destination, "knowledge", slug, "index.html")
  end

  def vector_fixture(source)
    FileUtils.mkdir_p(File.join(source, "_data"))
    %w[retrieval_samples vector_terms].each do |name|
      FileUtils.cp(File.expand_path("../_data/#{name}.json", __dir__), File.join(source, "_data", "#{name}.json"))
    end
    FileUtils.cp(File.expand_path("../playground/vector-retrieval.html", __dir__), File.join(source, "vectors.html"))
    File.write(File.join(source, "_layouts", "atlas.html"), "<!doctype html><title>{{ page.title }}</title><main>{{ content }}</main>")
  end

  def absent_everywhere(site, destination, slugs)
    published = site.collections.fetch("atlas_notes").docs.map { |doc| doc.data["slug"] }
    index = File.read(File.join(destination, "index.html"))
    sitemap = File.read(File.join(destination, "fixture-sitemap.txt"))
    slugs.each do |slug|
      assert(!published.include?(slug), "#{slug} leaked into the collection")
      assert(!index.include?("Fixture #{slug}"), "#{slug} leaked into the index")
      assert(!sitemap.include?("/knowledge/#{slug}/"), "#{slug} leaked into a generator")
      assert(!File.exist?(page_path(destination, slug)), "#{slug} has a direct output route")
    end
  end

  def expect_invalid(extra)
    with_fixture do |source, destination|
      note(source, "invalid", source_checked(extra))
      error = begin
        build(source, destination)
        nil
      rescue Jekyll::Errors::FatalException => caught
        caught
      end
      assert(!error.nil?, "invalid publication metadata should fail the build")
      assert(error.message.include?("_atlas_notes/invalid.md"), "failure must identify the source note")
      assert(!File.exist?(page_path(destination, "invalid")), "failed build wrote the invalid note")
    end
  end

  def entry_fixture(source)
    data = YAML.safe_load(File.read(File.expand_path("../_data/learning_entries.yml", __dir__)))
    data["entries"].map { |entry| entry["note"] }.push("agent-mcp-bridge").uniq.each { |slug| note(source, slug) }
    data["entries"].map { |entry| URI.parse(entry["lab"]).path }.uniq.each_with_index do |url, index|
      next if url.start_with?("/knowledge/")
      File.write(File.join(source, "entry-lab-#{index}.html"), "---\npermalink: #{url}\n---\n<p>Public fixture lab</p>")
    end
    paths = [{ "id" => "entry-path", "title" => "Fixture", "summary" => "Public entry tests", "steps" => data["entries"].map { |entry|
      {"id" => entry["practice"], "title" => "Public question", "question" => "Why?", "note" => entry["note"]}
    }}]
    FileUtils.mkdir_p(File.join(source, "_data"))
    File.write(File.join(source, "_data", "learning_paths.yml"), YAML.dump(paths))
    File.write(File.join(source, "_data", "learning_entries.yml"), YAML.dump(data))
    File.write(File.join(source, "_layouts", "atlas.html"), "<!doctype html><title>{{ page.title }}</title><main>{{ content }}</main>")
    FileUtils.cp(File.expand_path("../study/ai/index.html", __dir__), File.join(source, "ai.html"))
    data
  end

  def acceptance_fixture(source)
    data = JSON.parse(File.read(File.expand_path("../_data/agent_acceptance.json", __dir__)))
    FileUtils.mkdir_p(File.join(source, "_data"))
    File.write(File.join(source, "_data", "agent_acceptance.json"), JSON.generate(data))
    File.write(File.join(source, "_layouts", "atlas.html"), "<!doctype html><title>{{ page.title }}</title><main>{{ content }}</main>")
    FileUtils.cp(File.expand_path("../playground/agent-acceptance/index.html", __dir__), File.join(source, "acceptance.html"))
    data
  end

  def run
    check("AI entry chooser keeps all4 native public starts and escapes source copy") do
      with_fixture do |source, destination|
        data = entry_fixture(source)
        data["entries"][0]["summary"] = '<script>original fixture</script>'
        File.write(File.join(source, "_data", "learning_entries.yml"), YAML.dump(data))
        build(source, destination)
        output = File.read(File.join(destination, "study", "ai", "index.html"))
        assert(output.scan('data-entry-panel="').length == 4, "complete native entries survive without JS")
        assert(output.include?('/Brook-ZzQq.github.io/playground/python/#json-contracts'), "native entry respects baseurl and fragment")
        assert(output.include?('&lt;script&gt;original fixture&lt;/script&gt;') && !output.include?('<script>original fixture'), "public copy is escaped")
      end
    end

    check("AI entries reject private fields and unavailable or unsafe destinations before output") do
      %w[unknown schema count duplicate missing_note hidden_note missing_practice missing_lab external encoded query fragment].each do |mode|
        with_fixture do |source, destination|
          data = entry_fixture(source)
          row = data["entries"][0]
          data["private_note"] = "synthetic canary" if mode == "unknown"
          data["schema_version"] = true if mode == "schema"
          data["entries"].pop if mode == "count"
          data["entries"][1]["id"] = row["id"] if mode == "duplicate"
          row["note"] = "missing" if mode == "missing_note"
          note(source, row["note"], "published" => false) if mode == "hidden_note"
          row["practice"] = "unavailable-question" if mode == "missing_practice"
          row["lab"] = "/playground/missing/" if mode == "missing_lab"
          row["lab"] = "//example.test/" if mode == "external"
          row["lab"] = "/playground/%2e%2e/python/" if mode == "encoded"
          row["lab"] = "/playground/python/?private=synthetic" if mode == "query"
          row["lab"] = "/playground/python/#bad%20fragment" if mode == "fragment"
          File.write(File.join(source, "_data", "learning_entries.yml"), YAML.dump(data))
          begin
            build(source, destination, unpublished: true)
            assert(false, "invalid public entry must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?(mode == "hidden_note" ? "learning_paths.yml" : "Learning entries"), "identify public navigation failure")
            assert(!File.exist?(File.join(destination, "study", "ai", "index.html")), "no broken native entry written")
          end
        end
      end
    end

    check("Agent acceptance renders12 native definitions and preserves escaped full registry") do
      with_fixture do |source, destination|
        data = acceptance_fixture(source)
        data["cases"][0]["why"] = 'Original </script><script>fixture marker</script>'
        File.write(File.join(source, "_data", "agent_acceptance.json"), JSON.generate(data))
        build(source, destination)
        output = File.read(File.join(destination, "playground", "agent-acceptance", "index.html"))
        embedded = output.match(/<script type="application\/json" data-acceptance-registry>(.*?)<\/script>/m)
        assert(!embedded.nil? && !embedded[1].include?("</script>"), "full registry cannot terminate JSON script")
        assert(JSON.parse(embedded[1]) == data, "all authored public definitions survive safely")
        assert(output.scan('<h3>').length == 12, "all12 native definitions are complete")
        assert(output.include?('&lt;/script&gt;&lt;script&gt;fixture marker&lt;/script&gt;'), "native directory also escapes source copy")
      end
    end

    check("Agent acceptance rejects incomplete, private, coerced and unlabelled fault definitions") do
      %w[unknown schema count duplicate group fault reference budget title].each do |mode|
        with_fixture do |source, destination|
          data = acceptance_fixture(source)
          data["private_note"] = "synthetic canary" if mode == "unknown"
          data["schema_version"] = true if mode == "schema"
          data["cases"].pop if mode == "count"
          data["cases"][1]["id"] = data["cases"][0]["id"] if mode == "duplicate"
          data["cases"][0]["group"] = "fault" if mode == "group"
          data["cases"][8]["fault"] = "none" if mode == "fault"
          data["cases"][0]["reference"] = "mastered" if mode == "reference"
          data["cases"][0]["decisions"] = true if mode == "budget"
          data["cases"][0]["title"] = " " if mode == "title"
          File.write(File.join(source, "_data", "agent_acceptance.json"), JSON.generate(data))
          begin
            build(source, destination)
            assert(false, "invalid public suite must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("Agent acceptance"), "identify actual registry contract")
            assert(!File.exist?(File.join(destination, "playground", "agent-acceptance", "index.html")), "no malformed suite written")
          end
        end
      end
    end

    check("advertised entry and acceptance screens require their real source data") do
      %w[ai_learning agent_acceptance].each do |flag|
        with_fixture do |source, destination|
          File.write(File.join(source, "advertised.html"), "---\n#{flag}: true\n---\n<p>Public screen</p>")
          begin
            build(source, destination)
            assert(false, "advertised screen requires source")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?(flag == "ai_learning" ? "Learning entries" : "Agent acceptance"), "identify missing source")
            assert(!File.exist?(File.join(destination, "advertised.html")), "no broken screen written")
          end
        end
      end
    end

    check("legacy tutorial and checked research render through real Jekyll") do
      with_fixture do |source, destination|
        note(source, "legacy", "lab_url" => "/playground/python/")
        note(source, "checked", source_checked("ai_assisted" => false))
        site = build(source, destination)
        assert(site.collections.fetch("atlas_notes").docs.length == 2, "both valid notes must survive")
        %w[legacy checked].each do |slug|
          assert(File.read(page_path(destination, slug)).include?("Content marker: #{slug}"), "#{slug} was not rendered")
          assert(File.read(File.join(destination, "fixture-sitemap.txt")).include?("/knowledge/#{slug}/"), "#{slug} missing from generator")
        end
        index = File.read(File.join(destination, "index.html"))
        assert(index.include?("/Brook-ZzQq.github.io/knowledge/legacy/"), "project baseurl not applied")
        assert(index.include?('id="checked-preview"'), "valid notebook lookup failed")
      end
    end

    check("research without source checking stays absent, including --unpublished") do
      [false, true].each do |unpublished|
        with_fixture do |source, destination|
          note(source, "legacy")
          note(source, "pending", "kind" => "research", "review_status" => "needs_review")
          note(source, "no-status", "kind" => "research")
          note(source, "wrong-status", source_checked("review_status" => "reviewed"))
          site = build(source, destination, unpublished: unpublished)
          absent_everywhere(site, destination, %w[pending no-status wrong-status])
          assert(!File.read(File.join(destination, "index.html")).include?("pending-preview"), "notebook contains a hidden research preview")
          assert(File.exist?(page_path(destination, "legacy")), "legacy tutorial regressed")
        end
      end
    end

    check("explicit unpublished and draft notes stay absent under --unpublished") do
      with_fixture do |source, destination|
        note(source, "private", source_checked("published" => false))
        note(source, "draft", source_checked("draft" => true))
        note(source, "legacy-private", "published" => false)
        site = build(source, destination, unpublished: true)
        absent_everywhere(site, destination, %w[private draft legacy-private])
      end
    end

    check("checked research with missing commit fails before output") do
      expect_invalid("source_commit" => nil)
    end

    check("credential-bearing source URLs cannot be marked checked") do
      expect_invalid("sources" => [{ "title" => "Invalid fixture", "url" => "https://name:password@example.test/source" }])
    end

    check("source-check dates must follow analysis dates") do
      expect_invalid("reviewed_at" => "2026-11-02")
    end

    check("AI assistance must be explicit boolean metadata") do
      expect_invalid("ai_assisted" => "false")
    end

    check("a misspelled research kind cannot bypass source checking") do
      expect_invalid("kind" => "RESEARCH", "review_status" => "needs_review",
                     "source_commit" => nil)
    end

    check("quoted published and draft flags cannot accidentally publish notes") do
      %w[published draft].each do |key|
        expect_invalid(key => "false")
      end
    end

    check("demoting research removes stale output on the same destination") do
      with_fixture do |source, destination|
        note(source, "checked", source_checked)
        build(source, destination)
        assert(File.exist?(page_path(destination, "checked")), "first build should write checked research")
        note(source, "checked", source_checked("review_status" => "needs_review"))
        site = build(source, destination)
        absent_everywhere(site, destination, ["checked"])
        assert(!File.read(File.join(destination, "index.html")).include?("checked-preview"), "stale notebook preview remains")
      end
    end

    check("learning routes reference public notes and require unique stable IDs") do
      with_fixture do |source, destination|
        note(source, "legacy")
        FileUtils.mkdir_p(File.join(source, "_data"))
        path = [{ "id" => "route", "title" => "Real fixture route", "summary" => "Learning",
                  "steps" => [{ "id" => "first", "title" => "Read", "note" => "legacy", "question" => "Explain?" }] }]
        data_file = File.join(source, "_data", "learning_paths.yml")
        File.write(data_file, YAML.dump(path))
        site = build(source, destination)
        assert(site.collections.fetch("atlas_notes").docs.length == 1, "valid route should preserve notes")
        path[0]["steps"][0]["id"] = "route"
        File.write(data_file, YAML.dump(path))
        begin
          build(source, destination)
          assert(false, "duplicate route/step IDs must fail")
        rescue Jekyll::Errors::FatalException => error
          assert(error.message.include?("learning_paths.yml"), "identify invalid route data")
        end
      end
    end

    check("optional learning focus is bounded public text, not a coerced value") do
      ["Read the request status", 42, "", "x" * 401].each do |focus|
        with_fixture do |source, destination|
          note(source, "legacy")
          FileUtils.mkdir_p(File.join(source, "_data"))
          path = [{ "id" => "route", "title" => "Fixture", "summary" => "Learning",
                    "steps" => [{ "id" => "first", "title" => "Read", "note" => "legacy",
                                  "question" => "Explain?", "focus" => focus }] }]
          File.write(File.join(source, "_data", "learning_paths.yml"), YAML.dump(path))
          if focus == "Read the request status"
            site = build(source, destination)
            assert(site.data["learning_paths"][0]["steps"][0]["focus"] == focus, "valid focus retained")
          else
            begin
              build(source, destination)
              assert(false, "invalid focus must fail before rendering")
            rescue Jekyll::Errors::FatalException => error
              assert(error.message.include?("learning_paths.yml"), "identify invalid focus")
            end
          end
        end
      end
    end

    check("learning routes cannot link research removed by publication checks") do
      with_fixture do |source, destination|
        note(source, "pending", "kind" => "research", "review_status" => "needs_review")
        FileUtils.mkdir_p(File.join(source, "_data"))
        path = [{ "id" => "route", "title" => "Fixture", "summary" => "Learning",
                  "steps" => [{ "id" => "first", "title" => "Read", "note" => "pending", "question" => "Explain?" }] }]
        File.write(File.join(source, "_data", "learning_paths.yml"), YAML.dump(path))
        begin
          build(source, destination, unpublished: true)
          assert(false, "route to unpublished research must fail")
        rescue Jekyll::Errors::FatalException
          assert(!File.exist?(page_path(destination, "pending")), "hidden research must remain absent")
        end
      end
    end

    check("observatory validates its source catalog and fails unsafe links before output") do
      with_fixture do |source, destination|
        data = YAML.safe_load(File.read(File.expand_path("../_data/observatory.yml", __dir__)))
        FileUtils.mkdir_p(File.join(source, "_data"))
        data_file = File.join(source, "_data", "observatory.yml")
        File.write(data_file, YAML.dump(data))
        site = build(source, destination)
        assert(site.data["observatory"]["sources"].length == 18, "real source catalog should build")
        data["sources"][0]["url"] = "https://name:password@example.test/source"
        File.write(data_file, YAML.dump(data))
        begin
          build(source, destination)
          assert(false, "credential-bearing catalog links must fail")
        rescue Jekyll::Errors::FatalException => error
          assert(error.message.include?("observatory.yml"), "identify invalid source catalog")
        end
      end
    end

    check("observatory rejects broken reading references and invalid verification dates") do
      ["reference", "date", "duplicate"].each do |mode|
        with_fixture do |source, destination|
          data = YAML.safe_load(File.read(File.expand_path("../_data/observatory.yml", __dir__)))
          data["briefings"][0]["source_id"] = "missing" if mode == "reference"
          data["checked_on"] = "2026-02-30" if mode == "date"
          data["briefings"][0]["id"] = data["sources"][0]["id"] if mode == "duplicate"
          FileUtils.mkdir_p(File.join(source, "_data"))
          File.write(File.join(source, "_data", "observatory.yml"), YAML.dump(data))
          begin
            build(source, destination)
            assert(false, "invalid catalog #{mode} must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("observatory.yml"), "catalog #{mode} should report validation failure")
          end
        end
      end
    end

    check("automatic bibliography validates real bundled metadata before any no-JS rendering") do
      with_fixture do |source, destination|
        FileUtils.mkdir_p(File.join(source, "_data"))
        %w[observatory_feeds observatory_stream].each do |name|
          FileUtils.cp(File.expand_path("../_data/#{name}.json", __dir__), File.join(source, "_data", "#{name}.json"))
        end
        site = build(source, destination)
        assert(site.data["observatory_stream"]["latest"].length > 0, "real metadata snapshot should build")
      end
    end

    check("automatic bibliography rejects off-source, unsafe, duplicate and fake-reviewed records before output") do
      %w[host unsafe duplicate review date].each do |mode|
        with_fixture do |source, destination|
          FileUtils.mkdir_p(File.join(source, "_data"))
          FileUtils.cp(File.expand_path("../_data/observatory_feeds.json", __dir__), File.join(source, "_data", "observatory_feeds.json"))
          data = JSON.parse(File.read(File.expand_path("../_data/observatory_stream.json", __dir__)))
          row = data["latest"][0]
          row["url"] = "https://off-source.test/paper" if mode == "host"
          row["url"] = "javascript:alert(1)" if mode == "unsafe"
          data["latest"] << row if mode == "duplicate"
          row["review_status"] = "source_checked" if mode == "review"
          row["first_seen_at"] = "2026-02-30T00:00:00Z" if mode == "date"
          File.write(File.join(source, "_data", "observatory_stream.json"), JSON.dump(data))
          begin
            build(source, destination)
            assert(false, "invalid automatic metadata #{mode} must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("observatory_stream.json"), "identify automatic snapshot validation failure")
          end
        end
      end
    end

    check("reading guides link published method notes with three accurate topic slots") do
      with_fixture do |source, destination|
        %w[reading-ai-evidence reading-world-evidence].each { |slug| note(source, slug) }
        FileUtils.mkdir_p(File.join(source, "_data"))
        FileUtils.cp(File.expand_path("../_data/reading_guides.yml", __dir__), File.join(source, "_data", "reading_guides.yml"))
        site = build(source, destination)
        assert(site.data["reading_guides"].length == 3, "real reading guides should build")
      end
    end

    check("reading guides reject missing/duplicate topics, oversized outlines and unpublished methods") do
      %w[missing duplicate oversize unpublished].each do |mode|
        with_fixture do |source, destination|
          note(source, "reading-ai-evidence", mode == "unpublished" ? { "published" => false } : {})
          note(source, "reading-world-evidence")
          data = YAML.safe_load(File.read(File.expand_path("../_data/reading_guides.yml", __dir__)))
          data[0].delete("id") if mode == "missing"
          data[0]["id"] = "politics" if mode == "duplicate"
          data[0]["outline"] = "【研读提纲｜" + "字" * 1200 if mode == "oversize"
          FileUtils.mkdir_p(File.join(source, "_data"))
          File.write(File.join(source, "_data", "reading_guides.yml"), YAML.dump(data))
          begin
            build(source, destination)
            assert(false, "invalid guide #{mode} must fail before rendering")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("reading_guides.yml"), "identify invalid guide #{mode}")
          end
        end
      end
    end

    check("public search excludes drafts and unchecked research, including --unpublished") do
      with_fixture do |source, destination|
        FileUtils.mkdir_p(File.join(source, "_data"))
        File.write(File.join(source, "_data", "site_search.yml"), "entries: []\n")
        File.write(File.join(source, "search.json"), "---\nlayout: null\n---\n{{ site.data.search_index | jsonify }}")
        note(source, "tutorial")
        note(source, "checked", source_checked)
        note(source, "pending", { "kind" => "research", "review_status" => "needs_review" })
        note(source, "draft", { "draft" => true })
        note(source, "unpublished", { "published" => false })
        site = build(source, destination, unpublished: true)
        records = JSON.parse(File.read(File.join(destination, "search.json"))).fetch("entries")
        assert(records.length == 2, "only public tutorial and checked research enter search")
        assert(records.all? { |r| r["url"].start_with?("/Brook-ZzQq.github.io/knowledge/") }, "search links retain baseurl")
        assert(records.none? { |r| r.values.join.include?("Content marker:") }, "search stores metadata, not bodies")
        absent_everywhere(site, destination, %w[pending draft unpublished])
        note(source, "checked", source_checked({ "review_status" => "needs_review" }))
        build(source, destination, unpublished: true)
        records = JSON.parse(File.read(File.join(destination, "search.json"))).fetch("entries")
        assert(records.length == 1 && records[0]["title"] == "Fixture tutorial", "demotion removes stale search records on rebuild")
      end
    end

    check("search fails closed on unsafe or duplicate configured public entries") do
      ["//evil.test/x", "/../outside", "/valid"].each do |url|
        with_fixture do |source, destination|
          FileUtils.mkdir_p(File.join(source, "_data"))
          entry = { "kind" => "page", "title" => "Fixture", "summary" => "Public entry", "url" => url }
          entries = url == "/valid" ? [entry, entry] : [entry]
          File.write(File.join(source, "_data", "site_search.yml"), YAML.dump({ "entries" => entries }))
          begin
            build(source, destination)
            assert(false, "unsafe or duplicate search entries must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("site search"), "identify search configuration failure")
          end
        end
      end
    end

    check("evaluation teaching fixture builds with its declared labels and original scores") do
      with_fixture do |source, destination|
        FileUtils.mkdir_p(File.join(source, "_data"))
        FileUtils.cp(File.expand_path("../_data/evaluation_samples.json", __dir__), File.join(source, "_data", "evaluation_samples.json"))
        site = build(source, destination)
        assert(site.data["evaluation_samples"]["samples"].length == 20, "public synthetic fixture is available after validation")
      end
    end

    check("evaluation rejects unsafe/duplicate samples, impossible scores and misleading cohort labels") do
      %w[schema duplicate score ratio title].each do |mode|
        with_fixture do |source, destination|
          data = JSON.parse(File.read(File.expand_path("../_data/evaluation_samples.json", __dir__)))
          data["schema_version"] = 2 if mode == "schema"
          data["samples"][1]["id"] = data["samples"][0]["id"] if mode == "duplicate"
          data["samples"][0]["score"] = 101 if mode == "score"
          data["samples"][0]["labels"]["rare"] = 0 if mode == "ratio"
          data["scenarios"]["rare"] = "" if mode == "title"
          FileUtils.mkdir_p(File.join(source, "_data"))
          File.write(File.join(source, "_data", "evaluation_samples.json"), JSON.generate(data))
          begin
            build(source, destination)
            assert(false, "invalid evaluation data must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("evaluation_samples.json"), "identify invalid teaching fixture")
            assert(!File.exist?(File.join(destination, "index.html")), "invalid data fails before writing")
          end
        end
      end
    end

    check("spatial synthetic source builds with exactly four bounded blocks") do
      with_fixture do |source, destination|
        FileUtils.mkdir_p(File.join(source, "_data"))
        FileUtils.cp(File.expand_path("../_data/spatial_samples.json", __dir__), File.join(source, "_data", "spatial_samples.json"))
        site = build(source, destination)
        assert(site.data["spatial_samples"]["points"].length == 80, "validated original points are available")
      end
    end

    check("spatial source rejects malformed coordinates, blocks, labels and identity before writing") do
      %w[schema id coordinate block label unit].each do |mode|
        with_fixture do |source, destination|
          data = JSON.parse(File.read(File.expand_path("../_data/spatial_samples.json", __dir__)))
          data["schema_version"] = 2 if mode == "schema"
          data["points"][1]["id"] = data["points"][0]["id"] if mode == "id"
          data["points"][0]["x"] = 801 if mode == "coordinate"
          data["points"][0]["block"] = 3 if mode == "block"
          data["points"][0]["labels"]["zones"] = 2 if mode == "label"
          data["unit"] = "EPSG:4326" if mode == "unit"
          FileUtils.mkdir_p(File.join(source, "_data"))
          File.write(File.join(source, "_data", "spatial_samples.json"), JSON.generate(data))
          begin
            build(source, destination)
            assert(false, "invalid spatial source must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("spatial_samples.json"), "identify invalid spatial source")
            assert(!File.exist?(File.join(destination, "index.html")), "invalid spatial data fails before output")
          end
        end
      end
    end

    check("practice references require exactly the public permanent step IDs") do
      with_fixture do |source, destination|
        note(source, "legacy")
        FileUtils.mkdir_p(File.join(source, "_data"))
        path = [{ "id" => "route", "title" => "Fixture", "summary" => "Learning",
                  "steps" => [{ "id" => "first", "title" => "Read", "note" => "legacy", "question" => "Explain?" }] }]
        prompt = { "first" => { "hint" => "Original hint", "explanation" => "Original reference", "counterexample" => "A limitation" } }
        File.write(File.join(source, "_data", "learning_paths.yml"), YAML.dump(path))
        File.write(File.join(source, "_data", "practice_prompts.yml"), YAML.dump(prompt))
        site = build(source, destination)
        assert(site.data["practice_prompts"].keys == ["first"], "reference maps to a public question")
      end
    end

    check("practice rejects unknown/missing IDs, empty/oversized references and extra generated fields") do
      %w[unknown missing empty oversized extra].each do |mode|
        with_fixture do |source, destination|
          note(source, "legacy")
          FileUtils.mkdir_p(File.join(source, "_data"))
          path = [{ "id" => "route", "title" => "Fixture", "summary" => "Learning",
                    "steps" => [{ "id" => "first", "title" => "Read", "note" => "legacy", "question" => "Explain?" }] }]
          prompt = { "first" => { "hint" => "Original hint", "explanation" => "Original reference", "counterexample" => "A limitation" } }
          prompt["unknown"] = prompt["first"].dup if mode == "unknown"
          prompt.delete("first") if mode == "missing"
          prompt["first"]["hint"] = "" if mode == "empty"
          prompt["first"]["explanation"] = "x" * 2001 if mode == "oversized"
          prompt["first"]["grade"] = 100 if mode == "extra"
          File.write(File.join(source, "_data", "learning_paths.yml"), YAML.dump(path))
          File.write(File.join(source, "_data", "practice_prompts.yml"), YAML.dump(prompt))
          begin
            build(source, destination)
            assert(false, "invalid reference must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("practice_prompts.yml"), "identify invalid public reference")
            assert(!File.exist?(File.join(destination, "index.html")), "invalid references fail before writing")
          end
        end
      end
    end

    check("practice references run after publication and route validation") do
      with_fixture do |source, destination|
        note(source, "pending", "kind" => "research", "review_status" => "needs_review")
        FileUtils.mkdir_p(File.join(source, "_data"))
        path = [{ "id" => "route", "title" => "Fixture", "summary" => "Learning",
                  "steps" => [{ "id" => "first", "title" => "Read", "note" => "pending", "question" => "Explain?" }] }]
        prompt = { "first" => { "hint" => "Original hint", "explanation" => "Reference", "counterexample" => "Limit" } }
        File.write(File.join(source, "_data", "learning_paths.yml"), YAML.dump(path))
        File.write(File.join(source, "_data", "practice_prompts.yml"), YAML.dump(prompt))
        begin
          build(source, destination, unpublished: true)
          assert(false, "references must not bypass publication checks")
        rescue Jekyll::Errors::FatalException => error
          assert(error.message.include?("learning_paths.yml"), "public route validation runs first")
          assert(!File.exist?(page_path(destination, "pending")), "unverified research remains unwritten")
        end
      end
    end

    check("knowledge connections derive bounded metadata after public-note pruning") do
      with_fixture do |source, destination|
        note(source, "first")
        note(source, "second", "lab_url" => "/playground/#geo")
        note(source, "hidden", "published" => false)
        note(source, "draft", "draft" => true)
        note(source, "pending", "kind" => "research", "review_status" => "needs_review")
        FileUtils.mkdir_p(File.join(source, "_data"))
        config = { "schema_version" => 1, "ai_assisted" => true, "links" => [
          { "id" => "first-second", "from" => "first", "to" => "second", "kind" => "prepare", "reason" => "Original bounded suggestion" }
        ] }
        File.write(File.join(source, "_data", "knowledge_connections.yml"), YAML.dump(config))
        site = build(source, destination, unpublished: true)
        model = site.data["knowledge_model"]
        assert(model["notes"].map { |n| n["id"] } == %w[first second], "only public endpoints enter metadata")
        assert(model["notes"][0]["url"] == "/Brook-ZzQq.github.io/knowledge/first/", "project prefix is retained")
        assert(model["notes"][1]["lab_url"] == "/Brook-ZzQq.github.io/playground/#geo", "actual optional lab is retained")
        assert(model["notes"][0]["lab_url"].nil?, "reading-only note never gets a fake lab")
        assert(!JSON.generate(model).include?("Content marker"), "public bodies are not indexed")
        assert(!JSON.generate(model).include?("hidden"), "private title never enters graph metadata")
      end
    end

    check("knowledge edges cannot bypass publication, including --unpublished") do
      %w[hidden pending missing].each do |target|
        with_fixture do |source, destination|
          note(source, "first")
          note(source, "hidden", "published" => false)
          note(source, "pending", "kind" => "research", "review_status" => "needs_review")
          FileUtils.mkdir_p(File.join(source, "_data"))
          config = { "schema_version" => 1, "ai_assisted" => true, "links" => [
            { "id" => "bad-endpoint", "from" => "first", "to" => target, "kind" => "extend", "reason" => "No publication bypass" }
          ] }
          File.write(File.join(source, "_data", "knowledge_connections.yml"), YAML.dump(config))
          begin
            build(source, destination, unpublished: true)
            assert(false, "private or missing endpoint must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("knowledge_connections.yml"), "identify graph configuration")
            assert(!File.exist?(File.join(destination, "index.html")), "fail before public output")
          end
        end
      end
    end

    check("knowledge malformed editorial fields fail before output") do
      %w[schema disclosure duplicate pair self kind reason extra unsafe_lab].each do |mode|
        with_fixture do |source, destination|
          note(source, "first", "lab_url" => mode == "unsafe_lab" ? "javascript:alert(1)" : nil)
          note(source, "second")
          link = { "id" => "first-second", "from" => "first", "to" => "second", "kind" => "prepare", "reason" => "Original reason" }
          config = { "schema_version" => 1, "ai_assisted" => true, "links" => [link] }
          config["schema_version"] = 2 if mode == "schema"
          config["ai_assisted"] = "yes" if mode == "disclosure"
          config["links"] << link.dup if mode == "duplicate"
          config["links"] << link.merge("id" => "reverse", "from" => "second", "to" => "first") if mode == "pair"
          link["to"] = "first" if mode == "self"
          link["kind"] = "mastery" if mode == "kind"
          link["reason"] = "x" * 401 if mode == "reason"
          link["confidence"] = 1 if mode == "extra"
          FileUtils.mkdir_p(File.join(source, "_data"))
          File.write(File.join(source, "_data", "knowledge_connections.yml"), YAML.dump(config))
          begin
            build(source, destination)
            assert(false, "invalid graph must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("knowledge_connections.yml"), "identify malformed graph")
            assert(!File.exist?(File.join(destination, "index.html")), "invalid graph is unwritten")
          end
        end
      end
    end

    check("knowledge demotion removes old metadata and output on a valid rebuild") do
      with_fixture do |source, destination|
        note(source, "first")
        note(source, "second")
        FileUtils.mkdir_p(File.join(source, "_data"))
        file = File.join(source, "_data", "knowledge_connections.yml")
        File.write(file, YAML.dump({ "schema_version" => 1, "ai_assisted" => true, "links" => [
          { "id" => "link", "from" => "first", "to" => "second", "kind" => "extend", "reason" => "A suggestion" }
        ] }))
        build(source, destination)
        assert(File.exist?(page_path(destination, "second")), "public note initially exists")
        note(source, "second", "published" => false)
        File.write(file, YAML.dump({ "schema_version" => 1, "ai_assisted" => true, "links" => [] }))
        site = build(source, destination, unpublished: true)
        assert(site.data["knowledge_model"]["notes"].map { |n| n["id"] } == ["first"], "metadata removes demoted note")
        assert(!File.exist?(page_path(destination, "second")), "normal Jekyll cleanup removes old direct output")
      end
    end

    check("retrieval fixture renders complete versioned source and original annotations") do
      with_fixture do |source, destination|
        FileUtils.mkdir_p(File.join(source, "_data"))
        fixture = File.read(File.expand_path("../_data/retrieval_samples.json", __dir__))
        File.write(File.join(source, "_data", "retrieval_samples.json"), fixture)
        File.write(File.join(source, "retrieval.html"), "---\n---\n{% for f in site.data.retrieval_samples.fragments %}<p>{{ f.text | escape }}</p>{% endfor %}")
        site = build(source, destination)
        data = site.data["retrieval_samples"]
        assert(data["documents"].length == 4 && data["fragments"].length == 8, "original fixture identity")
        assert(data["tasks"].last["relevant_ids"].nil?, "free search has no inferred annotations")
        output = File.read(File.join(destination, "retrieval.html"))
        assert(output.include?("只适用于正式空间"), "whole scope statement survives rendering")
        assert(data["tasks"][0]["relevant_ids"] == %w[b-retention-trial c-retention-full], "explicit version/task reference is preserved")
      end
    end

    check("retrieval invalid IDs, references, bounds and fields fail before public output") do
      %w[duplicate reference version extra oversize terms].each do |mode|
        with_fixture do |source, destination|
          FileUtils.mkdir_p(File.join(source, "_data"))
          data = JSON.parse(File.read(File.expand_path("../_data/retrieval_samples.json", __dir__)))
          data["fragments"] << data["fragments"][0].dup if mode == "duplicate"
          data["tasks"][0]["relevant_ids"] << "unknown" if mode == "reference"
          data["documents"][0]["version"] = "latest" if mode == "version"
          data["fragments"][0]["private_url"] = "https://unused.test" if mode == "extra"
          data["fragments"][0]["text"] = "x" * 1501 if mode == "oversize"
          data["tasks"][0]["query"] = "a b c d e f g" if mode == "terms"
          File.write(File.join(source, "_data", "retrieval_samples.json"), JSON.generate(data))
          begin
            build(source, destination)
            assert(false, "invalid retrieval fixture must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("retrieval_samples.json"), "identify the actual invalid fixture")
            assert(!File.exist?(File.join(destination, "index.html")), "bad source fails before public writing")
          end
        end
      end
    end

    check("a real article download keeps the project prefix, filename and literal label/detail") do
      with_fixture do |source, destination|
        metadata = { "path" => "/assets/examples/fixture.zip", "filename" => "fixture.zip", "label" => "Get <literal>", "detail" => "Keep & scope" }
        note(source, "download", "download" => metadata)
        FileUtils.mkdir_p(File.join(source, "assets", "examples"))
        File.write(File.join(source, "assets", "examples", "fixture.zip"), "Synthetic file-existence fixture; ZIP payload checks run separately")
        FileUtils.mkdir_p(File.join(source, "_includes"))
        FileUtils.cp(File.expand_path("../_includes/note-download.html", __dir__), File.join(source, "_includes", "note-download.html"))
        File.write(File.join(source, "_layouts", "note.html"), "<!doctype html><title>Download</title>{% include note-download.html %}")
        build(source, destination)
        output = File.read(page_path(destination, "download"))
        assert(output.include?('/Brook-ZzQq.github.io/assets/examples/fixture.zip') && output.include?('download="fixture.zip"'), "actual native download path and name")
        assert(output.include?("Get &lt;literal&gt;") && output.include?("Keep &amp; scope"), "download metadata is literal text")
        assert(!output.include?("<literal>"), "download label cannot create markup")
      end
    end

    ["/assets/examples/missing.zip", "/assets/examples/../private.zip", "https://external.test/file.zip"].each do |path|
      check("unavailable or unsafe article download fails before output: #{path}") do
        with_fixture do |source, destination|
          note(source, "download", "download" => { "path" => path, "filename" => "fixture.zip", "label" => "Fixture", "detail" => "Synthetic" })
          error = begin
            build(source, destination)
            nil
          rescue Jekyll::Errors::FatalException => caught
            caught
          end
          assert(!error.nil? && error.message.include?("download requires"), "download validation must run in a real build")
          assert(error.message.include?("_atlas_notes/download.md"), "failure identifies its note")
          assert(!File.exist?(page_path(destination, "download")), "invalid download never reaches output")
        end
      end
    end

    check("an existing but excluded ZIP cannot be advertised as a public article download") do
      with_fixture do |source, destination|
        note(source, "download", "download" => { "path" => "/assets/examples/fixture.zip", "filename" => "fixture.zip", "label" => "Fixture", "detail" => "Synthetic" })
        FileUtils.mkdir_p(File.join(source, "assets", "examples"))
        File.write(File.join(source, "assets", "examples", "fixture.zip"), "Existing but excluded synthetic asset")
        error = begin
          build(source, destination, exclude: ["assets/examples/fixture.zip"])
          nil
        rescue Jekyll::Errors::FatalException => caught
          caught
        end
        assert(!error.nil? && error.message.include?("download requires"), "an on-disk file is not necessarily published")
        assert(!File.exist?(page_path(destination, "download")), "no unusable action reaches output")
      end
    end

    check("publication pruning happens before optional download validation, even under unpublished") do
      with_fixture do |source, destination|
        note(source, "hidden-download", "published" => false, "download" => { "path" => "private-invalid" })
        site = build(source, destination, unpublished: true)
        assert(site.collections.fetch("atlas_notes").docs.empty?, "a hidden note is not reintroduced by its download")
        assert(!File.exist?(page_path(destination, "hidden-download")), "no direct hidden route")
      end
    end

    check("native article choices keep exact public questions, original route and escaped labels") do
      with_fixture do |source, destination|
        note(source, "first")
        note(source, "unmapped")
        FileUtils.mkdir_p(File.join(source, "_data"))
        FileUtils.mkdir_p(File.join(source, "_includes"))
        FileUtils.cp(File.expand_path("../_includes/note-learning-paths.html", __dir__), File.join(source, "_includes", "note-learning-paths.html"))
        File.write(File.join(source, "_layouts", "note.html"), "<!doctype html><title>Choices</title>{% include note-learning-paths.html mode='jump' %}{% include note-learning-paths.html %}")
        paths = [{ "id" => "route", "title" => "Route <literal>", "summary" => "Fixture", "steps" => [
          { "id" => "first-q", "title" => "First <literal>", "note" => "first", "question" => "First?", "focus" => "Keep <scope>" },
          { "id" => "second-q", "title" => "Second & scope", "note" => "first", "question" => "Second?", "lab" => "/playground/", "lab_label" => "Actual fixture lab" }
        ] }]
        File.write(File.join(source, "_data", "learning_paths.yml"), YAML.dump(paths))
        build(source, destination)
        output = File.read(page_path(destination, "first"))
        assert(output.include?("本篇自解释问题（2）") && output.include?("再换一个角度（1）"), "public count/alternative are exact")
        assert(output.include?("/Brook-ZzQq.github.io/study/paths/#first-q"), "original first route remains")
        assert(output.include?("/Brook-ZzQq.github.io/study/practice/#second-q"), "alternate question has its real stable destination")
        assert(output.include?("First &lt;literal&gt;") && output.include?("Second &amp; scope") && output.include?("Keep &lt;scope&gt;"), "metadata remains literal text")
        assert(!output.include?("<literal>"), "source strings cannot become markup")
        unmatched = File.read(page_path(destination, "unmapped"))
        assert(!unmatched.include?("note-learning-questions"), "unmapped reading note gets no fake question")
      end
    end

    check("real Rouge rendering has one outer keyboard code region and retains complete code/line numbers") do
      with_fixture do |source, destination|
        note(source, "code")
        File.open(File.join(source, "_atlas_notes", "code.md"), "a") { |file| file.write("\n```python\nfor i in range(12):\n    print(i)\n```\n") }
        FileUtils.mkdir_p(File.join(source, "_includes"))
        FileUtils.cp(File.expand_path("../_includes/note-code.html", __dir__), File.join(source, "_includes", "note-code.html"))
        File.write(File.join(source, "_layouts", "note.html"), "<!doctype html><title>Code</title>{% include note-code.html body=content %}")
        build(source, destination, kramdown: { "input" => "GFM", "syntax_highlighter" => "rouge", "syntax_highlighter_opts" => { "block" => { "line_numbers" => true } } })
        output = File.read(page_path(destination, "code"))
        assert(output.include?('class="rouge-table"') && output.include?('class="lineno"'), "exercise the actual nested Rouge formatter")
        assert(output.scan('tabindex="0"').length == 1, "one keyboard stop per highlighted block")
        assert(output.include?('<div class="note-code-scroll" role="group"'), "numbered code has a named block scroll region")
        assert(!output.match?(/<pre[^>]*><code><table/), "layout table is not invalid phrasing content in pre/code")
        assert(output.include?('aria-label="代码，可横向滚动"'), "code region has its real interaction label")
        assert(output.include?('>print</span>') && output.include?('>range</span>'), "body code survives formatting")
        build(source, destination, kramdown: { "input" => "GFM", "syntax_highlighter" => "rouge", "syntax_highlighter_opts" => { "block" => { "line_numbers" => false } } })
        plain = File.read(page_path(destination, "code"))
        assert(!plain.include?('class="rouge-table"') && plain.include?('<pre class="highlight" tabindex="0"'), "non-numbered output keeps its valid pre/code form")
        assert(plain.scan('tabindex="0"').length == 1 && plain.include?('>print</span>'), "non-numbered code remains complete and keyboard accessible")
      end
    end

    check("downloaded original Skill keeps its real frontmatter and does not publish the include source") do
      with_fixture do |source, destination|
        relative = "skill-examples/catalog-evidence-guide/SKILL.md"
        original = File.expand_path("../_includes/" + relative, __dir__)
        FileUtils.mkdir_p(File.join(source, "_includes", File.dirname(relative)))
        FileUtils.cp(original, File.join(source, "_includes", relative))
        asset = File.join(source, "assets", "examples", "catalog-evidence-guide.txt")
        FileUtils.mkdir_p(File.dirname(asset))
        FileUtils.cp(File.expand_path("../assets/examples/catalog-evidence-guide.txt", __dir__), asset)
        build(source, destination)
        output = File.read(File.join(destination, "assets", "examples", "catalog-evidence-guide.txt"))
        assert(output.strip == File.read(original).strip, "no Jekyll stripping of the actual Skill header")
        match = output.match(/\A---\r?\n(.*?)\r?\n---\r?\n(.*)\z/m)
        assert(!match.nil?, "real frontmatter and body")
        data = YAML.safe_load(match[1])
        assert(data["name"] == "catalog-evidence-guide" && data["name"].length <= 64 && data["name"].match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/), "conservative spec name matches directory")
        assert(data["description"].is_a?(String) && data["description"].length.between?(1, 1024), "required bounded description")
        assert(data["compatibility"].length <= 500 && data["license"] == "MIT" && !match[2].strip.empty?, "optional fields and original body survive")
        assert(!File.exist?(File.join(destination, "_includes", relative)), "include source is not a public page")
      end
    end

    check("the original gradient data survives a real build with fixed synthetic8/4 roles") do
      with_fixture do |source, destination|
        FileUtils.mkdir_p(File.join(source, "_data"))
        FileUtils.cp(File.expand_path("../_data/gradient_samples.json", __dir__), File.join(source, "_data", "gradient_samples.json"))
        File.write(File.join(source, "gradient.html"), "---\n---\n{% for point in site.data.gradient_samples.samples %}<p data-sample=\"{{ point.id }}\">{{ point.split }}:{{ point.x }},{{ point.y }}</p>{% endfor %}")
        site = build(source, destination)
        points = site.data["gradient_samples"]["samples"]
        output = File.read(File.join(destination, "gradient.html"))
        assert(points.count { |p| p["split"] == "train" } == 8 && points.count { |p| p["split"] == "validation" } == 4, "actual fixed partitions")
        assert(output.scan('data-sample="').length == 12 && output.include?("train:-4,-6.8"), "complete original sample rows")
      end
    end

    check("malformed, nonfinite, duplicate or falsely measured gradient data fails before writing") do
      %w[unknown schema count duplicate type nonfinite bounds role variance provenance].each do |mode|
        with_fixture do |source, destination|
          data = JSON.parse(File.read(File.expand_path("../_data/gradient_samples.json", __dir__)))
          data["private_note"] = "synthetic" if mode == "unknown"
          data["schema_version"] = true if mode == "schema"
          data["samples"].pop if mode == "count"
          data["samples"][1]["id"] = data["samples"][0]["id"] if mode == "duplicate"
          data["samples"][0]["x"] = true if mode == "type"
          data["samples"][0]["y"] = Float::INFINITY if mode == "nonfinite"
          data["samples"][0]["x"] = 6 if mode == "bounds"
          data["samples"][0]["split"] = "validation" if mode == "role"
          data["samples"].select { |p| p["split"] == "train" }.each { |p| p["x"] = 1 } if mode == "variance"
          data["source_kind"] = "campus_measurement" if mode == "provenance"
          FileUtils.mkdir_p(File.join(source, "_data"))
          File.write(File.join(source, "_data", "gradient_samples.yml"), YAML.dump(data))
          begin
            build(source, destination)
            assert(false, "invalid gradient source must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("gradient fixture"), "identify actual data contract")
            assert(!File.exist?(File.join(destination, "index.html")), "reject before public writing")
          end
        end
      end
    end

    check("the actual foundations template renders13 honest states, native resources and escaped copy") do
      with_fixture do |source, destination|
        data = foundations_fixture(source)
        data["groups"][0]["topics"][0]["scope"] = '<script>synthetic marker</script>'
        File.write(File.join(source, "_data", "ai_foundations.yml"), YAML.dump(data))
        build(source, destination)
        output = File.read(File.join(destination, "study", "ai-foundations", "index.html"))
        assert(output.scan('data-foundation-topic="').length == 13, "all13 topics use the real template")
        assert(output.scan('data-foundation-state="planned"').length == 4, "four gaps remain explicit")
        assert(output.include?('&lt;script&gt;synthetic marker&lt;/script&gt;') && !output.include?('<script>synthetic marker'), "scope text stays escaped")
        assert(output.include?('/Brook-ZzQq.github.io/playground/linear-regression/'), "real lab retains project prefix")
        assert(output.include?('/Brook-ZzQq.github.io/knowledge/ml-task-loss/'), "native note resource")
      end
    end

    check("foundations reject fake planned resources, private fields and unsafe or nonexistent labs") do
      %w[unknown schema duplicate title state missing_note planned_resource practice_without_lab label_without_lab external query fragment encoded missing_page].each do |mode|
        with_fixture do |source, destination|
          data = foundations_fixture(source)
          topic = data["groups"][0]["topics"][0]
          data["enrollment_record"] = "synthetic" if mode == "unknown"
          data["schema_version"] = true if mode == "schema"
          data["groups"][1]["id"] = data["groups"][0]["id"] if mode == "duplicate"
          topic["title"] = " " if mode == "title"
          topic["state"] = "mastered" if mode == "state"
          topic["notes"] = ["unavailable"] if mode == "missing_note"
          topic["state"] = "planned" if mode == "planned_resource"
          topic["state"] = "practice" if mode == "practice_without_lab"
          topic["lab_label"] = "Fake action" if mode == "label_without_lab"
          if %w[external query fragment encoded missing_page].include?(mode)
            topic["lab_label"] = "Synthetic lab"
            topic["lab"] = {"external" => "https://example.test/", "query" => "/playground/python/?a=b", "fragment" => "/playground/python/#unverified", "encoded" => "/playground/%2e%2e/", "missing_page" => "/no-such-lab/"}.fetch(mode)
          end
          File.write(File.join(source, "_data", "ai_foundations.yml"), YAML.dump(data))
          begin
            build(source, destination)
            assert(false, "invalid foundations source must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("AI foundations"), "identify actual catalog contract")
            assert(!File.exist?(File.join(destination, "index.html")), "reject before public writing")
          end
        end
      end
    end

    check("foundations cannot link demoted or unchecked notes even with unpublished enabled") do
      ["demoted", "unchecked"].each do |mode|
        with_fixture do |source, destination|
          data = foundations_fixture(source)
          slug = data["groups"][0]["topics"][0]["notes"][0]
          note(source, slug, mode == "demoted" ? {"published" => false} : {"kind" => "research"})
          begin
            build(source, destination, unpublished: true)
            assert(false, "filtered note must not become a resource")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("AI foundations"), "publication pruning happens first")
            assert(!File.exist?(page_path(destination, slug)), "no hidden note route")
          end
        end
      end
    end

    check("a valid foundations rebuild removes a retired resource and its direct note output") do
      with_fixture do |source, destination|
        data = foundations_fixture(source)
        topic = data["groups"][0]["topics"][0]
        topic["notes"] << "retired"
        note(source, "retired")
        File.write(File.join(source, "_data", "ai_foundations.yml"), YAML.dump(data))
        build(source, destination)
        assert(File.exist?(page_path(destination, "retired")), "initial published output exists")
        note(source, "retired", "published" => false)
        topic["notes"].delete("retired")
        File.write(File.join(source, "_data", "ai_foundations.yml"), YAML.dump(data))
        build(source, destination, unpublished: true)
        output = File.read(File.join(destination, "study", "ai-foundations", "index.html"))
        assert(!output.include?("/knowledge/retired/"), "native resource removed")
        assert(!File.exist?(page_path(destination, "retired")), "normal Jekyll cleanup removes retired article")
      end
    end

    check("advertised foundations and gradient screens require their actual source data") do
      %w[gradient ai_foundations].each do |flag|
        with_fixture do |source, destination|
          File.write(File.join(source, "advertised.html"), "---\n#{flag}: true\n---\n<p>Actual screen requires data</p>")
          begin
            build(source, destination)
            assert(false, "advertised screen without source must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?(flag == "gradient" ? "gradient fixture" : "AI foundations"), "identify required source")
            assert(!File.exist?(File.join(destination, "advertised.html")), "no broken advertised screen is written")
          end
        end
      end
    end

    check("the actual gradient template escapes script terminators while preserving complete data") do
      with_fixture do |source, destination|
        FileUtils.mkdir_p(File.join(source, "_data"))
        data = JSON.parse(File.read(File.expand_path("../_data/gradient_samples.json", __dir__)))
        data["description"] = 'Synthetic </script><script>alert("not executed")</script> marker'
        File.write(File.join(source, "_data", "gradient_samples.json"), JSON.generate(data))
        FileUtils.cp(File.expand_path("../playground/linear-regression.html", __dir__), File.join(source, "gradient.html"))
        File.write(File.join(source, "_layouts", "atlas.html"), "<!doctype html><title>{{ page.title }}</title><main>{{ content }}</main>")
        build(source, destination)
        output = File.read(File.join(destination, "playground", "linear-regression", "index.html"))
        embedded = output.match(/<script type="application\/json" id="gradient-data">(.*?)<\/script>/m)
        assert(!embedded.nil?, "actual inline data script exists")
        assert(!embedded[1].include?("</script>"), "literal terminator cannot break out of JSON")
        assert(JSON.parse(embedded[1]) == data, "full safe data decodes without loss")
        assert(output.scan('<th scope="row">').length == 12, "native samples remain complete without JS")
      end
    end

    check("the actual vector template preserves all14 lexical terms and8 source fragments safely") do
      with_fixture do |source, destination|
        vector_fixture(source)
        registry = JSON.parse(File.read(File.join(source, "_data", "vector_terms.json")))
        corpus = JSON.parse(File.read(File.join(source, "_data", "retrieval_samples.json")))
        registry["description"] = 'Original </script><script>alert("not executed")</script> registry'
        corpus["disclosure"] = 'Fictional </script><script>alert("not executed")</script> corpus'
        File.write(File.join(source, "_data", "vector_terms.json"), JSON.generate(registry))
        File.write(File.join(source, "_data", "retrieval_samples.json"), JSON.generate(corpus))
        build(source, destination)
        output = File.read(File.join(destination, "playground", "vector-retrieval", "index.html"))
        {"vector-corpus-data" => corpus, "vector-registry-data" => registry}.each do |id, original|
          embedded = output.match(/<script type="application\/json" id="#{id}">(.*?)<\/script>/m)
          assert(!embedded.nil? && !embedded[1].include?("</script>"), "actual JSON script cannot break its element")
          assert(JSON.parse(embedded[1]) == original, "full public input decodes without loss")
        end
        assert(output.scan('id="vector-source-').length == 9, "eight complete source headings and one source link")
        assert(output.include?("不改变试用空间的7天保留期"), "full qualification remains in the native source")
        assert(output.include?('/Brook-ZzQq.github.io/assets/examples/retrieval-vectors.zip'), "real download keeps the project prefix")
        vocabulary = output.match(/固定词项：(.*?)。<\/p>/m)
        assert(!vocabulary.nil? && vocabulary[1].scan("<span>").length == 14, "all14 terms remain in the native vocabulary")
      end
    end

    check("vector registry rejects incorrect schemas, vocabularies, provenance and private fields before writing") do
      %w[schema unknown kind identity corpus_identity policy count duplicate empty whitespace noncanonical term_bound description missing_corpus fragment_count].each do |mode|
        with_fixture do |source, destination|
          vector_fixture(source)
          path = File.join(source, "_data", "vector_terms.json")
          data = JSON.parse(File.read(path))
          data["schema_version"] = true if mode == "schema"
          data["private_note"] = "synthetic canary" if mode == "unknown"
          data["source_kind"] = "semantic_embedding" if mode == "kind"
          data["id"] = "another-model" if mode == "identity"
          data["corpus_id"] = "another-corpus" if mode == "corpus_identity"
          data["feature_policy"] = "word-tokenizer" if mode == "policy"
          data["vocabulary"].pop if mode == "count"
          data["vocabulary"][1] = data["vocabulary"][0] if mode == "duplicate"
          data["vocabulary"][0] = "" if mode == "empty"
          data["vocabulary"][0] = "two terms" if mode == "whitespace"
          data["vocabulary"][0] = "Ａ" if mode == "noncanonical"
          data["vocabulary"][0] = "x" * 25 if mode == "term_bound"
          data["description"] = "x" * 501 if mode == "description"
          File.write(path, JSON.generate(data))
          FileUtils.rm(File.join(source, "_data", "retrieval_samples.json")) if mode == "missing_corpus"
          if mode == "fragment_count"
            corpus_path = File.join(source, "_data", "retrieval_samples.json")
            corpus = JSON.parse(File.read(corpus_path))
            corpus["fragments"] << corpus["fragments"].last.merge("id" => "additional-fragment")
            File.write(corpus_path, JSON.generate(corpus))
          end
          begin
            build(source, destination)
            assert(false, "invalid vector source must fail")
          rescue Jekyll::Errors::FatalException => error
            assert(error.message.include?("vector registry"), "identify the actual registry contract: #{mode}")
            assert(!File.exist?(File.join(destination, "index.html")), "reject before public writing")
          end
        end
      end
    end

    check("advertised vector screen requires source but removing it leaves the original retrieval source valid") do
      with_fixture do |source, destination|
        vector_fixture(source)
        build(source, destination)
        target = File.join(destination, "playground", "vector-retrieval", "index.html")
        assert(File.exist?(target), "first valid output exists")
        FileUtils.rm(File.join(source, "_data", "vector_terms.json"))
        begin
          build(source, destination)
          assert(false, "advertised vector screen without registry must fail")
        rescue Jekyll::Errors::FatalException => error
          assert(error.message.include?("vector registry"), "identify missing required registry")
        end
        FileUtils.rm(File.join(source, "vectors.html"))
        site = build(source, destination)
        assert(site.data["retrieval_samples"]["fragments"].length == 8, "existing literal corpus is retained")
        assert(!File.exist?(target), "normal real Jekyll cleanup removes retired screen")
      end
    end

    puts "#{@failures.empty? ? 'PASS' : 'FAIL'} study publication: #{@cases} cases, #{@assertions} assertions, #{@failures.length} failures"
    exit(@failures.empty? ? 0 : 1)
  end
end

StudyPublicationChecks.new.run
