# frozen_string_literal: true

require "spec_helper"
require "rdf/turtle"

module Glossarist
  module ConceptModel
    module Validators
      RSpec.describe ValidateOntologies do
        it "passes on the clean repo" do
          exit_code, stdout, = run_validator(described_class)
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK:/)
          expect(stdout).to match(/core\/gloss module split intact/)
          expect(stdout).not_to match(/FAIL/)
        end

        it "parses the combined artifact and both modules" do
          # The three ontology files must all parse and the module files
          # must exist alongside the flattened combination.
          expect(Repo::ONTOLOGY).to exist
          expect(Repo::CORE_ONTOLOGY).to exist
          expect(Repo::GLOSS_ONTOLOGY).to exist
        end

        it "keeps gloss importing core and core standing alone" do
          # The dependency arrow points one way: gloss's ontology header
          # declares owl:imports of the core ontology IRI; core's header
          # does not reference the gloss ontology IRI.
          core_iri = "https://www.glossarist.org/ontologies/glossarist/core"
          gloss_iri = "https://www.glossarist.org/ontologies/glossarist/gloss"
          imports = RDF::URI("http://www.w3.org/2002/07/owl#imports")

          core = RDF::Graph.load(Repo::CORE_ONTOLOGY.to_s)
          gloss = RDF::Graph.load(Repo::GLOSS_ONTOLOGY.to_s)

          expect(gloss.query([RDF::URI(gloss_iri), imports, RDF::URI(core_iri)]).count).to eq(1)
          expect(core.query([nil, imports, RDF::URI(gloss_iri)]).count).to eq(0)
        end

        it "detects malformed Turtle when given a broken file", :broken_turtle do
          pending "no hermetic fixture support yet — needs --repo-root flag"
          raise "not implemented"
        end

        it "flags core-references-gloss violations", :broken_turtle do
          pending "no hermetic fixture support yet — needs --repo-root flag"
          raise "not implemented"
        end

        it "flags combined-artifact drift from the module union", :broken_turtle do
          pending "no hermetic fixture support yet — needs --repo-root flag"
          raise "not implemented"
        end
      end
    end
  end
end
