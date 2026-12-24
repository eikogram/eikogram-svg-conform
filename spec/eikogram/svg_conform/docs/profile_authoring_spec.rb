# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

# Executes every example in docs/profile_authoring.adoc. Examples are blocks
# written as `[source,yaml,id=name]` or `[source,ruby,id=name]`.
PROFILE_GUIDE_EXAMPLES = File.read(
  File.expand_path("../../../../docs/profile_authoring.adoc", __dir__),
).scan(/^\[source,(yaml|ruby),id=(\w+)\]\n----\n(.*?)\n----$/m)
  .map { |lang, id, body| { lang: lang, id: id, body: body } }.freeze

RSpec.describe "docs/profile_authoring.adoc" do # rubocop:disable RSpec/DescribeClass
  let(:examples) { PROFILE_GUIDE_EXAMPLES }
  let(:yaml_examples) { examples.select { |e| e[:lang] == "yaml" } }
  let(:ruby_examples) { examples.select { |e| e[:lang] == "ruby" } }
  let(:tmpdir) { Dir.mktmpdir }
  let(:validator) { Eikogram::SvgConform::Validator.new }

  after { FileUtils.remove_entry(tmpdir) }

  def example(id)
    found = examples.find { |e| e[:id] == id }
    raise "no example #{id}" unless found

    found[:body]
  end

  def write_example(id)
    path = File.join(tmpdir, "#{id}.yml")
    File.write(path, example(id))
    path
  end

  def svg(view_box: true, fill: "black")
    vb = view_box ? ' viewBox="0 0 10 10"' : ""
    '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"' \
      "#{vb}><rect width=\"5\" height=\"5\" fill=\"#{fill}\"/></svg>"
  end

  def failed_ids(result)
    result.errors.map(&:requirement_id).uniq
  end

  def run_ruby(id, **locals)
    context = Object.new
    b = context.instance_eval { binding }
    locals.each { |k, v| b.local_variable_set(k, v) }
    b.eval(example(id)) # rubocop:disable Security/Eval
    b
  end

  it "has examples to test" do
    expect(yaml_examples).not_to be_empty
    expect(ruby_examples).not_to be_empty
    expect(examples.map { |e| e[:id] }.uniq.size).to eq(examples.size)
  end

  describe "claims about built-in profiles" do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let(:builtin_names) do
      Dir.glob(File.join(Eikogram::SvgConform::Profile::PROFILES_DIR, "*.yml"))
        .map { |path| File.basename(path, ".yml") }
    end
    let(:guide_text) do
      File.read(File.expand_path("../../../../docs/profile_authoring.adoc",
                                 __dir__))
    end

    it "only says a built-in profile imports another if it does" do
      claimed = guide_text.split(/\n\s*\n/).flat_map do |paragraph|
        flat = paragraph.gsub(/\s+/, " ")
        next [] unless flat.include?("built-in") && flat.include?("`import`")

        builtin_names.select { |name| flat.include?("`#{name}`") }
      end

      claimed.each do |name|
        profile = Eikogram::SvgConform::Profile.load_from_file(
          File.join(Eikogram::SvgConform::Profile::PROFILES_DIR, "#{name}.yml"),
        )
        expect(profile.import).not_to be_nil,
                                      "guide says #{name} uses import, but it has none"
      end
    end

    it "states that no built-in profile uses import, which is true" do
      users = builtin_names.select do |name|
        Eikogram::SvgConform::Profile.load_from_file(
          File.join(Eikogram::SvgConform::Profile::PROFILES_DIR, "#{name}.yml"),
        ).import
      end

      expect(users).to be_empty
      expect(guide_text.gsub(/\s+/, " "))
        .to include("No built-in profile does.")
    end
  end

  it "documents an outcome for every YAML example" do
    expect(yaml_examples.map { |e| e[:id] })
      .to match_array(%w[minimal_profile colors_overlay])
  end

  describe "every YAML example" do
    PROFILE_GUIDE_EXAMPLES.select { |e| e[:lang] == "yaml" }.each do |ex|
      it "#{ex[:id]} loads with Profile.load_from_file" do
        profile = Eikogram::SvgConform::Profile.load_from_file(write_example(ex[:id]))

        expect(profile.name).to be_a(String)
        expect(profile.requirements).not_to be_empty
        expect(profile.requirements.map(&:id)).to all(be_a(String))
      end
    end
  end

  describe "minimal_profile" do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let(:profile) do
      Eikogram::SvgConform::Profile.load_from_file(write_example("minimal_profile"))
    end

    it "fails a sample with no viewBox and a red fill" do
      result = validator.validate(svg(view_box: false, fill: "red"),
                                  profile: profile)

      expect(result.valid?).to be(false)
      expect(failed_ids(result)).to eq(%w[viewbox_required colors])
    end

    it "passes a sample with a viewBox and black fill" do
      expect(validator.validate(svg, profile: profile).valid?).to be(true)
    end

    it "links the remediation to its requirement" do
      expect(profile.get_remediation("fix_viewbox").targets)
        .to eq(["viewbox_required"])
      expect(profile.requirements.map(&:id))
        .to include(*profile.get_remediation("fix_viewbox").targets)
    end

    it "reports the remediation on the diagnostic" do
      result = validator.validate(svg(view_box: false), profile: profile)
      diagnostic = result.to_lens_core_report.to_h["diagnostics"].first

      expect(diagnostic["remediation"])
        .to eq("Add missing viewBox attribute")
    end
  end

  describe "colors_overlay" do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let(:overlay) do
      Eikogram::SvgConform::Profile.load_from_file(write_example("colors_overlay"))
    end

    it "keeps import as a name without resolving it" do
      expect(overlay.import).to eq("base")
      expect(overlay.requirements.map(&:id)).to eq(["colors"])
    end

    it "is valid for a red fill on its own" do
      expect(validator.validate(svg(fill: "red"), profile: overlay).valid?)
        .to be(true)
    end

    it "composes onto base as documented" do
      b = run_ruby("compose_with_base",
                   overlay_path: write_example("colors_overlay"))
      composed = b.local_variable_get(:composed)

      expect(composed.requirements.map(&:id))
        .to match_array(%w[namespace viewbox_required namespace_attributes
                           colors])
      expect(composed.name).to eq("example-overlay")
      expect(validator.validate(svg(fill: "red"), profile: composed).valid?)
        .to be(true)
      expect(failed_ids(validator.validate(svg(view_box: false),
                                           profile: composed)))
        .to eq(["viewbox_required"])
    end

    it "does not change the cached base profile" do
      run_ruby("compose_with_base",
               overlay_path: write_example("colors_overlay"))

      expect(Eikogram::SvgConform::Profiles.get(:base).requirements.map(&:id))
        .to eq(%w[namespace viewbox_required namespace_attributes])
    end
  end

  describe "Ruby examples" do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let(:profile_path) { write_example("minimal_profile") }
    let(:profile) { Eikogram::SvgConform::Profile.load_from_file(profile_path) }

    it "load_profile loads the profile" do
      b = run_ruby("load_profile", profile_path: profile_path)
      loaded = b.local_variable_get(:profile)

      expect(loaded.name).to eq("example-minimal")
      expect(loaded.requirement_count).to eq(2)
    end

    it "read_coverage lists requirements in order" do
      b = run_ruby("read_coverage", profile: profile)
      matrix = b.local_variable_get(:matrix)

      expect(matrix.keys).to eq(%w[viewbox_required colors])
      expect(matrix["colors"][:type]).to eq("ColorRestrictionsRequirement")
      expect(matrix["colors"][:coverage][:scope]).to eq("color-restriction")
    end

    it "validate_sample reports the failing requirements" do
      b = run_ruby("validate_sample", profile: profile,
                                      svg_content: svg(view_box: false,
                                                       fill: "red"))

      expect(b.local_variable_get(:result).valid?).to be(false)
      expect(failed_ids(b.local_variable_get(:result)))
        .to eq(%w[viewbox_required colors])
    end

    it "read_citations returns the profile and requirement citations" do
      skip "lens_core is not installed" unless Eikogram::SvgConform.lens_core_available?

      b = run_ruby("read_citations", profile: profile,
                                     svg_content: svg(view_box: false))

      expect(b.local_variable_get(:profile_citations)).to eq(
        [{ "uri" => "https://example.org/svg-house-style",
           "label" => "Example house style" }],
      )
      expect(b.local_variable_get(:diagnostic_citations)).to eq(
        [{ "uri" => "https://example.org/svg-house-style#viewbox",
           "label" => "House style, viewBox" }],
      )
    end

    it "has a spec for every Ruby example" do
      tested = %w[compose_with_base load_profile read_coverage
                  validate_sample read_citations]
      expect(ruby_examples.map { |e| e[:id] }).to match_array(tested)
    end
  end
end
