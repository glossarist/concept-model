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
          expect(stdout).to match(/core\/gloss\/units\/re\/register module split intact/)
          expect(stdout).not_to match(/FAIL/)
        end

        it "parses the combined artifact and all modules" do
          # The combined ontology file and every module file must parse and
          # exist alongside the flattened combination.
          expect(Repo::ONTOLOGY).to exist
          expect(Repo::CORE_ONTOLOGY).to exist
          expect(Repo::GLOSS_ONTOLOGY).to exist
          expect(Repo::UNITS_ONTOLOGY).to exist
        end

        it "keeps gloss and units importing core and core standing alone" do
          # The dependency arrows point one way: gloss's and units's
          # ontology headers declare owl:imports of the core ontology IRI;
          # core's header does not reference the gloss or units ontology
          # IRIs.
          core_iri  = "https://www.glossarist.org/ontologies/glossarist/core"
          gloss_iri = "https://www.glossarist.org/ontologies/glossarist/gloss"
          units_iri = "https://www.glossarist.org/ontologies/glossarist/units"
          imports = RDF::URI("http://www.w3.org/2002/07/owl#imports")

          core  = RDF::Graph.load(Repo::CORE_ONTOLOGY.to_s)
          gloss = RDF::Graph.load(Repo::GLOSS_ONTOLOGY.to_s)
          units = RDF::Graph.load(Repo::UNITS_ONTOLOGY.to_s)

          expect(gloss.query([RDF::URI(gloss_iri), imports, RDF::URI(core_iri)]).count).to eq(1)
          expect(units.query([RDF::URI(units_iri), imports, RDF::URI(core_iri)]).count).to eq(1)
          expect(core.query([nil, imports, RDF::URI(gloss_iri)]).count).to eq(0)
          expect(core.query([nil, imports, RDF::URI(units_iri)]).count).to eq(0)
        end

        it "keeps units referencing no gloss-module term" do
          # The chain is core ← gloss ← units: units may reuse core terms
          # (gloss:Reference) but must not reference any term DEFINED by
          # the gloss module.
          declaration_types = %w[
            http://www.w3.org/2002/07/owl#Class
            http://www.w3.org/2002/07/owl#ObjectProperty
            http://www.w3.org/2002/07/owl#DatatypeProperty
            http://www.w3.org/2002/07/owl#TransitiveProperty
          ].map { |u| RDF::URI(u) }

          gloss = RDF::Graph.load(Repo::GLOSS_ONTOLOGY.to_s)
          gloss_terms = declaration_types.flat_map { |t|
            gloss.query([nil, RDF.type, t]).map { |st| st.subject.to_s }
          }.to_set

          units = RDF::Graph.load(Repo::UNITS_ONTOLOGY.to_s)
          offending = units.query([nil, nil, nil]).select do |st|
            st.object.uri? &&
              st.object.to_s.start_with?("https://www.glossarist.org/ontologies/") &&
              gloss_terms.include?(st.object.to_s)
          end

          expect(offending).to be_empty
        end

        it "defines the agent machinery in core only" do
          # concept-model#97 increment 4: Agent/Person/Organization are
          # register machinery, so they live in the CORE module. No later
          # module (gloss, units) may define them, and neither later
          # module may reference them (the generic one-way check above
          # covers the reference direction for gloss→core terms; this
          # pins the definition site).
          agent_terms = %w[
            https://www.glossarist.org/ontologies/Agent
            https://www.glossarist.org/ontologies/Person
            https://www.glossarist.org/ontologies/Organization
            https://www.glossarist.org/ontologies/agentName
            https://www.glossarist.org/ontologies/agentRole
            https://www.glossarist.org/ontologies/agentEmail
            https://www.glossarist.org/ontologies/agentUri
            https://www.glossarist.org/ontologies/hasAffiliation
          ]

          core = RDF::Graph.load(Repo::CORE_ONTOLOGY.to_s)
          core_defined = agent_terms.select do |term|
            core.query([RDF::URI(term), nil, nil]).any?
          end
          expect(core_defined).to eq(agent_terms)

          [Repo::GLOSS_ONTOLOGY, Repo::UNITS_ONTOLOGY].each do |path|
            mod = RDF::Graph.load(path.to_s)
            offending = agent_terms.select do |term|
              mod.query([RDF::URI(term), nil, nil]).any?
            end
            expect(offending).to be_empty, "#{path.basename} defines agent terms: #{offending.join(', ')}"
          end
        end

        # ── Hermetic fixture runs (repo_root:) ──────────────────────────

        # Fixture roots mirror the checkout layout: <root>/ontologies/
        # with the four Turtle artifacts the validator reads.
        def ontology_fixture(name)
          File.expand_path("../fixtures/ontologies/#{name}", __dir__)
        end

        it "passes on a minimal synthetic module split" do
          exit_code, stdout, = run_validator(described_class, repo_root: ontology_fixture("passing"))
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK:/)
          expect(stdout).to match(/core\/gloss\/units\/re\/register module split intact/)
        end

        it "flags core-references-gloss violations" do
          # One-way dependency: core.ttl carries an rdfs:seeAlso of a
          # term DEFINED by the later gloss module. The combined artifact
          # includes the same triple, so ONLY the dependency check fires.
          exit_code, _stdout, stderr = run_validator(
            described_class, repo_root: ontology_fixture("core-references-gloss"),
          )
          expect(exit_code).to eq(1)
          expect(stderr).to include("Module-split errors:")
          expect(stderr).to match(
            %r{core\.ttl must not reference later-module term .*GlossThing},
          )
        end

        it "flags combined-artifact drift from the module union" do
          # glossarist.ttl carries one extra triple (gloss:Ghost) found in
          # no module — union parity broken, modules themselves clean.
          exit_code, _stdout, stderr = run_validator(
            described_class, repo_root: ontology_fixture("union-drift"),
          )
          expect(exit_code).to eq(1)
          expect(stderr).to include("Module-split errors:")
          expect(stderr).to match(
            /glossarist\.ttl is not the union of core\.ttl \+ gloss\.ttl \+ units\.ttl \+ re\.ttl \+ register\.ttl/,
          )
          expect(stderr).to match(/only in combined: .*Ghost/)
        end

        it "detects malformed Turtle when given a broken file", :broken_turtle do
          pending "no hermetic fixture support yet — needs --repo-root flag"
          raise "not implemented"
        end
      end
    end
  end
end
