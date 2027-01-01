# frozen_string_literal: true

require "spec_helper"

module Glossarist
  module ConceptModel
    module Validators
      RSpec.describe CheckIso19135ModelDrift do
        it "passes on the clean repo" do
          exit_code, stdout, = run_validator(described_class)
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK: models\/register matches the ISO 19135:2025 conceptual model/)
          expect(stdout).to match(/24 classes, 8 enumerations/)
        end

        it "passes on a hermetic fixture matching the snapshot" do
          exit_code, stdout, = run_validator(described_class, repo_root: fixture("passing"))
          expect(exit_code).to eq(0), stderr_message(stdout)
          expect(stdout).to match(/OK: models\/register matches the ISO 19135:2025 conceptual model/)
        end

        it "flags an enumeration literal missing from the LUTAML enum" do
          exit_code, _stdout, stderr = run_validator(described_class, repo_root: fixture("drift"))
          expect(exit_code).to eq(1)
          expect(stderr).to include("DRIFT enum RegisterItemClassRelationType")
          expect(stderr).to include('literals missing ["has-part"]')
        end

        def fixture(name)
          File.expand_path("../fixtures/iso19135-drift/#{name}", __dir__)
        end
      end
    end
  end
end
