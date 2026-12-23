# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::SvgConform::Profile, "#coverage_matrix" do # rubocop:disable RSpec/SpecFilePathFormat
  def coverage_for(profile_name, requirement_id)
    Eikogram::SvgConform::Profiles.get(profile_name)
      .coverage_matrix.fetch(requirement_id).fetch(:coverage)
  end

  describe "external-resource requirements" do
    it "covers ExternalReferencesRequirement in svg_2_secure_static" do
      coverage = coverage_for(:svg_2_secure_static,
                              "svg2.secure_static.external_reference")

      expect(coverage[:scope]).to eq("external-resources")
      expect(coverage[:elements]).to eq(["style"])
      expect(coverage[:attributes]).to include(
        "href", "xlink:href", "style", "fill", "filter", "cursor"
      )
    end

    it "covers NoExternalCssRequirement in no_external_css" do
      coverage = coverage_for(:no_external_css, "no_external_css")

      expect(coverage).to include(
        elements: %w[style link],
        attributes: %w[style rel href],
        scope: "external-resources",
      )
    end

    it "drops NoExternalCssRequirement names whose checks are disabled" do
      requirement = Eikogram::SvgConform::Requirements::NoExternalCssRequirement.new(
        check_style_elements: false, check_link_elements: false,
      )

      expect(requirement.coverage).to include(elements: [],
                                              attributes: ["style"])
    end

    it "covers NoExternalFontsRequirement in metanorma-sample" do
      id = requirement_id_of(:"metanorma-sample",
                             Eikogram::SvgConform::Requirements::NoExternalFontsRequirement)

      expect(coverage_for(:"metanorma-sample", id)).to include(
        elements: %w[style],
        attributes: %w[style],
        scope: "external-resources",
      )
    end

    it "does not claim font-face coverage the SAX check never inspects" do
      requirement = Eikogram::SvgConform::Requirements::NoExternalFontsRequirement.new(
        id: "fonts", check_font_face: true, check_style_fonts: false,
      )

      expect(requirement.coverage).to include(elements: [], attributes: [])
    end

    it "covers NoExternalImagesRequirement in metanorma-sample" do
      id = requirement_id_of(:"metanorma-sample",
                             Eikogram::SvgConform::Requirements::NoExternalImagesRequirement)

      expect(coverage_for(:"metanorma-sample", id)).to include(
        elements: ["image"],
        attributes: %w[href xlink:href style],
        scope: "external-resources",
      )
    end
  end

  describe "reference requirements" do
    it "covers LinkValidationRequirement in metanorma-sample" do
      id = requirement_id_of(:"metanorma-sample",
                             Eikogram::SvgConform::Requirements::LinkValidationRequirement)

      expect(coverage_for(:"metanorma-sample", id)).to include(
        elements: [],
        attributes: %w[href xlink:href src action formaction cite longdesc
                       usemap],
        scope: "references",
      )
    end

    it "covers IdReferenceRequirement in metanorma-sample" do
      id = requirement_id_of(:"metanorma-sample",
                             Eikogram::SvgConform::Requirements::IdReferenceRequirement)
      coverage = coverage_for(:"metanorma-sample", id)

      expect(coverage[:scope]).to eq("references")
      expect(coverage[:attributes]).to include(
        "id", "href", "xlink:href", "style", "fill", "clip-path",
        "aria-labelledby", "for"
      )
    end

    it "covers IdCollectionRequirement in metanorma-sample" do
      id = requirement_id_of(:"metanorma-sample",
                             Eikogram::SvgConform::Requirements::IdCollectionRequirement)

      expect(coverage_for(:"metanorma-sample", id)).to include(
        elements: [], attributes: ["id"], scope: "references",
      )
    end

    it "covers InvalidIdReferencesRequirement in lucid_fix" do
      coverage = coverage_for(:lucid_fix, "invalid_id_references")

      expect(coverage).to include(elements: ["use"], scope: "references")
      expect(coverage[:attributes]).to include(
        "id", "href", "xlink:href", "style", "fill", "clip-path", "mask"
      )
    end

    it "limits InvalidIdReferencesRequirement to its enabled checks" do
      requirement = Eikogram::SvgConform::Requirements::InvalidIdReferencesRequirement.new(
        check_use_elements: false, check_other_references: false,
      )

      expect(requirement.coverage).to include(elements: [],
                                              attributes: ["id"])
    end
  end

  def requirement_id_of(profile_name, klass)
    Eikogram::SvgConform::Profiles.get(profile_name).requirements
      .find { |requirement| requirement.is_a?(klass) }.id
  end
end
