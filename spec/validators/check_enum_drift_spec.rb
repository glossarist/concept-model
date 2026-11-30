# frozen_string_literal: true

require "spec_helper"

module Glossarist
  module ConceptModel
    module Validators
      RSpec.describe CheckEnumDrift do
        it "passes on the clean repo" do
          exit_code, stdout, = run_validator(described_class)
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK:/)
          expect(stdout).to match(/all consistent/)
          expect(stdout).not_to match(/FAIL/)
        end

        # ── Hermetic fixture runs (repo_root:) ──────────────────────────

        # Fixture roots mirror the checkout layout: <root>/ontologies/
        # taxonomies, <root>/ontologies/shapes, <root>/models, and
        # <root>/schemas/v3/concept.yaml.
        def enum_fixture(name)
          File.expand_path("../fixtures/enum-drift/#{name}", __dir__)
        end

        it "drift-checks a closed enum backed only by a taxonomy scheme + lutaml model" do
          # The `role` scheme has no concept.yaml enum — the generalized
          # pairing (taxonomy ↔ LUTAML, by snake_case name) must accept
          # the matching fixture pair.
          exit_code, stdout, = run_validator(described_class, repo_root: enum_fixture("passing"))
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK: 1 taxonomies/)
          expect(stdout).to match(/all consistent/)
        end

        it "flags taxonomy values absent from the lutaml model" do
          # Scheme carries gamma; the Role enum model does not. The
          # scheme ⊆ model requirement is violated, offender named.
          exit_code, _stdout, stderr = run_validator(described_class, repo_root: enum_fixture("drift"))
          expect(exit_code).to eq(1)
          expect(stderr).to include("DRIFT taxonomy vs LUTAML for 'role' (Role):")
          expect(stderr).to match(/scheme values absent from model: \["gamma"\]/)
        end

        it "does not double-register a scheme already paired with a schema enum" do
          # concept.yaml pairs `role` here, so ONLY the schema-vs-taxonomy
          # check may fire — the taxonomy-vs-lutaml path must skip it.
          exit_code, _stdout, stderr = run_validator(
            described_class, repo_root: enum_fixture("schema-paired"),
          )
          expect(exit_code).to eq(1)
          expect(stderr.scan(/DRIFT/).length).to eq(1)
          expect(stderr).to include("DRIFT schema vs taxonomy for 'role':")
          expect(stderr).not_to include("DRIFT taxonomy vs LUTAML")
        end
      end
    end
  end
end
