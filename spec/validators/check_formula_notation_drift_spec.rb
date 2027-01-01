# frozen_string_literal: true

require "spec_helper"

module Glossarist
  module ConceptModel
    module Validators
      RSpec.describe CheckFormulaNotationDrift do
        it "passes on the clean repo" do
          exit_code, stdout, = run_validator(described_class)
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK: FormulaNotation matches Plurimath::Math::VALID_TYPES/)
          expect(stdout).to match(/formula examples parse/)
        end

        it "passes on a hermetic fixture whose four declaration sites agree" do
          exit_code, stdout, = run_validator(
            described_class,
            repo_root: fixture("passing"),
          )
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK: FormulaNotation matches Plurimath/)
        end

        it "flags a schema enum missing a Plurimath notation and an unparseable example" do
          exit_code, _stdout, stderr = run_validator(
            described_class,
            repo_root: fixture("drift"),
          )
          expect(exit_code).to eq(1)
          expect(stderr).to include("DRIFT FormulaNotation vs Plurimath (schemas/v3/formula.yaml)")
          expect(stderr).to include('missing from concept-model: ["typst"]')
          expect(stderr).to include("does not parse as \"nonsense\"")
        end

        def fixture(name)
          File.expand_path("../fixtures/formula-notation-drift/#{name}", __dir__)
        end
      end
    end
  end
end
