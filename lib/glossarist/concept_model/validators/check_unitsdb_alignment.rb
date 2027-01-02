# frozen_string_literal: true

require "yaml"

module Glossarist
  module ConceptModel
    module Validators
      # CheckUnitsdbAlignment — keeps the units module aligned with the
      # unitsdb schema (unitsml/unitsdb, the UnitsML authoritative data
      # model). Compares the unitsdb entity properties recorded in
      # reference-docs/unitsdb-2025-model.yaml with models/units/*.lutaml
      # through an explicit projection table:
      #
      #   - every unitsdb field is either projected onto one or more LUTAML
      #     attributes (each of which must exist in the model) or declared
      #     deferred with a reason;
      #   - an unprojected, undeclared unitsdb field is drift and fails.
      #
      # Adding a unitsdb field therefore fails CI until the model or the
      # deferral allow-list is updated. The projection table mirrors the
      # field-alignment notes in the unit model definitions.
      #
      # It also parses every unitsml_expression in the unit / quantity
      # example fixtures with the UnitsML notation (Plurimath :unitsml,
      # unitsml/unitsml) so the examples are known-valid expressions.
      #
      # +repo_root:+ resolves paths against an alternate checkout root
      # (hermetic fixtures); default is the gem checkout, unchanged.
      class CheckUnitsdbAlignment < Glossarist::ConceptModel::Validator
        ATTR_RE = /^\s*\+([a-zA-Z_][a-zA-Z0-9_]*):/.freeze

        # unitsdb entity => model file + projection (unitsdb field => LUTAML
        # attributes) + deferred (unitsdb field => reason).
        ALIGNMENT = {
          "Unit" => {
            file: "Unit",
            projection: {
              "canonical_conversion" => %w[conversion],
              "identifiers" => %w[id notations],
              "names" => %w[name],
              "quantity_reference" => %w[quantity_kinds],
              "references" => %w[references],
              "root" => %w[root],
              "root_units" => %w[composition],
              "scale_reference" => %w[scale],
              "symbols" => %w[symbol],
              "unit_system_reference" => %w[unit_systems],
            },
            deferred: {
              "logarithmic_conversion" => "logarithmic basis carried by Scale (gloss:Scale.logarithmic)",
              "short" => "dataset concept identifier convention (glossarist-ruby); the register unit id is the UnitsML code",
              "status" => "lifecycle status stays in the generic items core (items.status / valid_from / valid_to)",
            },
          },
          "Quantity" => {
            file: "QuantityKind",
            projection: {
              "dimension_reference" => %w[dimension],
              "equivalence_class" => %w[equivalence_class],
              "identifiers" => %w[id notations],
              "names" => %w[name],
              "quantity_type" => %w[quantity_type],
              "references" => %w[references],
            },
            deferred: {
              "short" => "deliberately deferred — the kebab-case id carries it",
            },
          },
          "Prefix" => {
            file: "UnitPrefix",
            projection: {
              "base" => %w[base],
              "identifiers" => %w[id notations],
              "names" => %w[name],
              "power" => %w[power],
              "references" => %w[references],
              "symbols" => %w[symbol],
            },
            deferred: {
              "short" => "the UnitsML code id doubles as the prefix short name",
            },
          },
          "Dimension" => {
            file: "Dimension",
            projection: {
              "amount_of_substance" => %w[amount_of_substance],
              "currency" => %w[currency],
              "dimensionless" => %w[dimensionless],
              "electric_current" => %w[electric_current],
              "identifiers" => %w[id],
              "length" => %w[length],
              "luminous_intensity" => %w[luminous_intensity],
              "mass" => %w[mass],
              "names" => %w[name],
              "plane_angle" => %w[plane_angle],
              "references" => %w[references],
              "thermodynamic_temperature" => %w[thermodynamic_temperature],
              "time" => %w[time],
            },
            deferred: {
              "short" => "dataset concept identifier convention (glossarist-ruby)",
            },
          },
          "Scale" => {
            file: "Scale",
            projection: {
              "identifiers" => %w[id notations],
              "names" => %w[name],
              "operations" => %w[operations],
              "properties" => %w[continuous ordered logarithmic interval ratio],
              "references" => %w[references],
            },
            deferred: {},
          },
          "UnitSystem" => {
            file: "UnitSystem",
            projection: {
              "base_units" => %w[acceptable],
              "identifiers" => %w[id notations],
              "names" => %w[name],
              "references" => %w[references],
            },
            deferred: {},
          },
        }.freeze

        def initialize(repo_root: nil)
          @repo_root = repo_root
        end

        def run
          snap_path = reference_docs / "unitsdb-2025-model.yaml"
          unless snap_path.file?
            return fail_with("FAIL: missing #{snap_path} — the unitsdb schema snapshot")
          end

          snap = YAML.load_file(snap_path.to_s)
          entities = snap["entities"] || {}
          failures = []
          field_count = 0

          entities.each do |entity, decl|
            fields = Array(decl["fields"]).map(&:to_s)
            config = ALIGNMENT[entity]
            unless config
              failures << "unitsdb entity #{entity} has no alignment declaration in CheckUnitsdbAlignment::ALIGNMENT"
              next
            end
            attrs = model_attrs(config[:file])
            if attrs.nil?
              failures << "missing LUTAML model models/units/#{config[:file]}.lutaml"
              next
            end
            fields.each do |field|
              field_count += 1
              if config[:projection].key?(field)
                targets = config[:projection][field]
                if targets.empty?
                  failures << "#{entity}.#{field}: projected to no attribute and not declared deferred"
                end
                targets.each do |attr|
                  unless attrs.include?(attr)
                    failures << "#{entity}.#{field}: projection attribute #{attr} missing from models/units/#{config[:file]}.lutaml"
                  end
                end
              elsif config[:deferred].key?(field)
                next
              else
                failures << "DRIFT #{entity}.#{field}: unitsdb field is neither projected onto models/units/#{config[:file]}.lutaml nor declared deferred"
              end
            end
            stale = (config[:projection].keys + config[:deferred].keys) - fields
            stale.each do |field|
              failures << "#{entity}.#{field}: alignment mapping names a field absent from the unitsdb schema snapshot"
            end
          end

          failures.concat(example_expression_failures)

          if failures.empty?
            ok("OK: units models align with the unitsdb schema " \
               "(#{entities.size} entities, #{field_count} fields projected or deferred); " \
               "unitsml_expression examples parse")
          else
            fail_with("FAIL: #{failures.length} unitsdb alignment issue(s)", failures)
          end
        end

        private

        def root
          @root ||= @repo_root ? Pathname.new(@repo_root).expand_path : Repo::ROOT
        end

        def reference_docs
          root / "reference-docs"
        end

        # Every unitsml_expression in the unit/quantity example fixtures must
        # parse in the UnitsML notation through Plurimath (the notation
        # vocabulary authority; "unitsml" is a FormulaNotation member).
        def example_expression_failures
          failures = []
          Dir.glob("#{root}/schemas/v3/examples/*.yaml").sort.each do |file|
            next unless File.basename(file).match?(/unit-|quantity-kind-/)

            YAML.load_stream(File.read(file)).compact.each do |doc|
              next unless doc.is_a?(Hash) && doc["unitsml_expression"]

              expr = doc["unitsml_expression"].to_s
              begin
                require "plurimath"
                Plurimath::Math.parse(expr, :unitsml)
              rescue StandardError => e
                failures << "#{File.basename(file)}[#{doc["id"]}]: " \
                            "unitsml_expression #{expr.inspect} does not parse as UnitsML: " \
                            "#{e.class}: #{e.message.lines.first&.strip}"
              end
            end
          end
          failures
        end

        def model_attrs(file)
          path = root / "models/units/#{file}.lutaml"
          return nil unless path.file?

          File.read(path.to_s).scan(ATTR_RE).flatten.to_set
        end
      end
    end
  end
end
