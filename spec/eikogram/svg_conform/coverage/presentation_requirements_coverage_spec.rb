# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Structure and presentation requirement coverage" do # rubocop:disable RSpec/DescribeClass
  def coverage_of(profile_name, requirement_id)
    Eikogram::SvgConform::Profiles.get(profile_name).coverage_matrix
      .fetch(requirement_id).fetch(:coverage)
  end

  it "covers the viewBox of the svg element" do
    expect(coverage_of(:base, "viewbox_required")).to eq(
      elements: ["svg"], attributes: ["viewBox"], attribute_patterns: [],
      scope: "root-element"
    )
  end

  it "covers the configured namespaces of every element" do
    expect(coverage_of(:base, "namespace")).to eq(
      elements: [], attributes: ["xmlns"],
      attribute_patterns: ["{http://www.w3.org/2000/svg}*"],
      scope: "element-namespace"
    )
  end

  it "does not limit namespace coverage to the svg element" do
    svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1" ' \
          'xmlns:x="urn:bad"><x:foo/></svg>'
    result = Eikogram::SvgConform::Validator.new.validate(svg, profile: :base)

    expect(result.errors.map(&:requirement_id)).to include("namespace")
    expect(coverage_of(:base, "namespace")[:elements]).to be_empty
  end

  it "adds the RDF namespaces when the requirement allows RDF metadata" do
    coverage = coverage_of(:svg_1_2_rfc_with_rdf, "namespace_validation")
    requirement = Eikogram::SvgConform::Profiles.get(:svg_1_2_rfc_with_rdf)
      .get_requirement("namespace_validation")

    expect(requirement.allow_rdf_metadata).to be(true)
    expect(coverage[:attribute_patterns]).to include(
      "{http://www.w3.org/1999/02/22-rdf-syntax-ns#}*",
    )
  end

  it "lists the RDF namespaces it enforces when nothing else is allowed" do
    # Validation then allows only RDF_NAMESPACES (allowed_namespaces +
    # RDF_NAMESPACES in validate_sax_element), so coverage must list them.
    requirement = Eikogram::SvgConform::Requirements::NamespaceRequirement.new(
      allowed_namespaces: [], allow_rdf_metadata: true,
    )

    expect(requirement.coverage[:attribute_patterns]).to eq(
      Eikogram::SvgConform::Requirements::NamespaceRequirement::RDF_NAMESPACES
        .map { |namespace| "{#{namespace}}*" },
    )
  end

  it "lists denied namespaces as patterns" do
    requirement = Eikogram::SvgConform::Requirements::NamespaceRequirement.new(
      allowed_namespaces: [], disallowed_namespaces: ["lucid"],
    )

    expect(requirement.coverage).to include(attribute_patterns: ["{lucid}*"])
  end

  it "covers the color attributes and their style properties" do
    coverage = coverage_of(:svg_1_2_rfc, "color_restrictions")

    expect(coverage).to eq(
      elements: [],
      attributes: %w[fill stroke color stop-color flood-color lighting-color
                     style],
      attribute_patterns: %w[fill stroke color stop-color flood-color
                             lighting-color].map { |name| "style:#{name}" },
      scope: "color-restriction",
    )
  end

  it "covers the font-family attribute" do
    expect(coverage_of(:svg_1_2_rfc, "font_family")).to eq(
      elements: [], attributes: ["font-family"], attribute_patterns: [],
      scope: "font-family"
    )
  end

  it "covers the elements and path data text-as-path inspects" do
    expect(coverage_of(:"metanorma-sample", "text_as_path")).to eq(
      elements: %w[text image path], attributes: ["d"],
      attribute_patterns: [], scope: "text-as-path"
    )
  end

  it "covers the promotable style properties" do
    coverage = coverage_of(:svg_1_2_rfc, "style_promotion")

    expect(coverage).to include(attributes: ["style"],
                                scope: "style-promotion")
    expect(coverage[:attribute_patterns]).to eq(
      Eikogram::SvgConform::Requirements::StylePromotionRequirement::PROMOTABLE_PROPERTIES
        .map { |property| "style:#{property}" },
    )
  end

  describe "SVG 1.1 document grammar" do
    let(:matrix) { Eikogram::SvgConform::Profiles.get(:svg_1_1_full_static).coverage_matrix }

    it "keeps document scope for every rule entry" do
      entries = matrix.select { |_, entry| entry[:type] == "Svg11DocumentRequirement" }

      expect(entries.size).to eq(Eikogram::SvgConform::Requirements::Svg11DocumentRequirement::RULES.size)
      entries.each_value do |entry|
        expect(entry[:coverage]).to eq(
          elements: [], attributes: [], attribute_patterns: [], scope: "document",
        )
      end
    end
  end
end
