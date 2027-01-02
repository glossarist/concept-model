# frozen_string_literal: true

require "yaml"
require "json_schemer"

module Glossarist
  module ConceptModel
    module Validators
      # ValidateExamples — validates every YAML file under
      # schemas/v3/examples/ against the appropriate schema.
      #
      # Schema choice:
      #   "*-agent-*", "*organization*"              → agents module schemas
      #   "*-dimension-*", "*-quantity-kind-*", "*-prefix-*",
      #   "*-unit-*"                                 → units module schemas
      #   "*-localized*", "*-designation-*", etc. → localized-concept.yaml
      #   "*-register*"                            → register.yaml
      #   otherwise                                → concept.yaml
      #
      # Multi-doc files: doc 0 uses the filename-indicated schema;
      # docs 1..N use localized-concept.
      class ValidateExamples < Glossarist::ConceptModel::Validator
        # Agents module (concept-model#97 increment 4). Checked before the
        # units and glossary markers; the hyphenated suffixes cannot
        # collide with existing example filenames.
        AGENTS_SCHEMA_MARKERS = {
          "agent"        => "agent-",
          "organization" => "organization",
        }.freeze

        # Units module (concept-model#97 increment 2). Checked before the
        # glossary markers; the hyphenated suffixes cannot collide with
        # existing example filenames. unit-system precedes unit — the
        # hyphenated filename contains the bare unit marker.
        UNITS_SCHEMA_MARKERS = {
          "dimension"     => "dimension-",
          "quantity"      => "quantity-kind-",
          "prefix"        => "prefix-",
          "unit_system"   => "unit-system-",
          "scale"         => "scale-",
          "unit"          => "unit-",
        }.freeze

        def run
          files = Dir.glob("#{Repo::EXAMPLES_DIR}/*.yaml").sort
          return fail_with("no example files found under #{Repo::EXAMPLES_DIR}") if files.empty?

          schemas = load_schemas
          failures = []

          files.each do |path|
            primary_schema_name = schema_for_filename(File.basename(path))
            primary_schema = schemas[primary_schema_name]
            loc_schema     = schemas["localized-concept"]

            docs = YAML.load_stream(File.read(path))
            docs.each_with_index do |doc, i|
              next if doc.nil?
              # Formula example files hold one formula entity per document
              # (several notations); every document validates against the
              # formula schema, not only the first.
              schema = (i.zero? || primary_schema_name == "formula" ? primary_schema : loc_schema)
              schemer = JSONSchemer.schema(schema, format: false)
              unless schemer.valid?(doc)
                errors = schemer.validate(doc).to_a
                label = errors.map { |e| e.fetch("error", e.inspect) }.first
                failures << "#{File.basename(path)}[doc #{i}]: #{label} (against #{basename_for(schema)})"
              end
            end
          end

          if failures.empty?
            ok("OK: #{files.length} example files validated")
          else
            fail_with("FAIL: #{failures.length} example doc(s) failed validation", failures)
          end
        end

        private

        def load_schemas
          {
            "concept"          => YAML.load_file(Repo::CONCEPT_SCHEMA),
            "localized-concept" => YAML.load_file(Repo::LOCALIZED_SCHEMA),
            "register"         => YAML.load_file(Repo::REGISTER_SCHEMA),
            "figure"           => YAML.load_file(Repo::SCHEMAS_DIR / "figure.yaml"),
            "formula"          => YAML.load_file(Repo::SCHEMAS_DIR / "formula.yaml"),
            "agent"            => YAML.load_file(Repo::SCHEMAS_DIR / "agent.yaml"),
            "organization"     => YAML.load_file(Repo::SCHEMAS_DIR / "organization.yaml"),
            "unit"             => YAML.load_file(Repo::SCHEMAS_DIR / "unit.yaml"),
            "quantity"         => YAML.load_file(Repo::SCHEMAS_DIR / "quantity.yaml"),
            "prefix"           => YAML.load_file(Repo::SCHEMAS_DIR / "prefix.yaml"),
            "dimension"        => YAML.load_file(Repo::SCHEMAS_DIR / "dimension.yaml"),
            "scale"            => YAML.load_file(Repo::SCHEMAS_DIR / "scale.yaml"),
            "unit_system"      => YAML.load_file(Repo::SCHEMAS_DIR / "unit-system.yaml"),
            "concept-version-status" => YAML.load_file(Repo::SCHEMAS_DIR / "concept-version-status.yaml"),
            "register-item"    => YAML.load_file(Repo::SCHEMAS_DIR / "register-item.yaml"),
            "register-relation" => YAML.load_file(Repo::SCHEMAS_DIR / "register-relation.yaml"),
          }
        end

        def schema_for_filename(name)
          lower = name.downcase
          AGENTS_SCHEMA_MARKERS.each do |schema, marker|
            return schema if lower.include?(marker)
          end
          UNITS_SCHEMA_MARKERS.each do |schema, marker|
            return schema if lower.include?(marker)
          end
          return "concept-version-status" if lower.include?("concept-version-status")
          return "register-item"     if lower.include?("register-item")
          return "register-relation" if lower.include?("register-relation")
          return "figure"            if lower.include?("non-verbal-entit") || lower.include?("non-verbal-entities")
          return "formula"           if lower.include?("formula")
          return "register"          if Repo::REGISTER_MARKERS.any? { |m| lower.include?(m) }
          return "localized-concept" if Repo::LOCALIZED_MARKERS.any? { |m| lower.include?(m) }
          "concept"
        end

        def basename_for(schema_hash)
          case schema_hash
          when YAML.load_file(Repo::CONCEPT_SCHEMA)    then "concept.yaml"
          when YAML.load_file(Repo::LOCALIZED_SCHEMA)  then "localized-concept.yaml"
          when YAML.load_file(Repo::REGISTER_SCHEMA)   then "register.yaml"
          else "<unknown>"
          end
        end
      end
    end
  end
end
