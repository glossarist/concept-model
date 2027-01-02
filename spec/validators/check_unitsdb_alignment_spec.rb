# frozen_string_literal: true

require "spec_helper"

module Glossarist
  module ConceptModel
    module Validators
      RSpec.describe CheckUnitsdbAlignment do
        it "passes on the clean repo" do
          exit_code, stdout, = run_validator(described_class)
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK: units models align with the unitsdb schema/)
          expect(stdout).to match(/6 entities, 50 fields/)
        end

        it "passes on a hermetic fixture whose fields are projected or deferred" do
          exit_code, stdout, = run_validator(described_class, repo_root: fixture("passing"))
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/1 entities, 13 fields/)
        end

        it "flags a unitsml_expression that does not parse as UnitsML" do
          exit_code, _stdout, stderr = run_validator(described_class, repo_root: fixture("bad-expression"))
          expect(exit_code).to eq(1)
          expect(stderr).to include("unitsml_expression")
          expect(stderr).to include("does not parse as UnitsML")
        end

        it "flags an unprojected unitsdb field" do
          exit_code, _stdout, stderr = run_validator(described_class, repo_root: fixture("drift"))
          expect(exit_code).to eq(1)
          expect(stderr).to include("DRIFT Unit.new_field")
          expect(stderr).to include("neither projected")
        end

        def fixture(name)
          File.expand_path("../fixtures/unitsdb-alignment/#{name}", __dir__)
        end
      end
    end
  end
end
