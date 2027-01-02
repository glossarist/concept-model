# frozen_string_literal: true

require "spec_helper"

module Glossarist
  module ConceptModel
    RSpec.describe Repo do
      it "exposes canonical paths under the gem root" do
        expect(described_class::ROOT).to be_a(Pathname)
        expect(described_class::ROOT).to exist
      end

      it "points at the canonical ontology file" do
        expect(described_class::ONTOLOGY.to_s).to end_with("ontologies/glossarist.ttl")
        expect(described_class::ONTOLOGY).to exist
      end

      it "points at the ontology module split" do
        expect(described_class::CORE_ONTOLOGY.to_s).to end_with("ontologies/core.ttl")
        expect(described_class::CORE_ONTOLOGY).to exist
        expect(described_class::GLOSS_ONTOLOGY.to_s).to end_with("ontologies/gloss.ttl")
        expect(described_class::GLOSS_ONTOLOGY).to exist
        expect(described_class::UNITS_ONTOLOGY.to_s).to end_with("ontologies/units.ttl")
        expect(described_class::UNITS_ONTOLOGY).to exist
        expect(described_class::RE_ONTOLOGY.to_s).to end_with("ontologies/re.ttl")
        expect(described_class::RE_ONTOLOGY).to exist
        expect(described_class::REGISTER_ONTOLOGY.to_s).to end_with("ontologies/register.ttl")
        expect(described_class::REGISTER_ONTOLOGY).to exist
        expect(described_class::MODULE_ONTOLOGIES).to eq(
          [
            described_class::CORE_ONTOLOGY,
            described_class::GLOSS_ONTOLOGY,
            described_class::UNITS_ONTOLOGY,
            described_class::RE_ONTOLOGY,
            described_class::REGISTER_ONTOLOGY,
          ],
        )
      end

      it "points at the SHACL shapes file" do
        expect(described_class::SHACL.to_s).to end_with("ontologies/shapes/glossarist.shacl.ttl")
        expect(described_class::SHACL).to exist
      end

      it "points at the concept schema" do
        expect(described_class::CONCEPT_SCHEMA.to_s).to end_with("schemas/v3/concept.yaml")
        expect(described_class::CONCEPT_SCHEMA).to exist
      end

      it "exposes the EXTERNAL_LUTAML_TYPES allowlist" do
        expect(described_class::EXTERNAL_LUTAML_TYPES).to include("LocalizedString", "String")
      end
    end
  end
end
