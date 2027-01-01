# frozen_string_literal: true

require "yaml"
require "rdf/turtle"

module Glossarist
  module ConceptModel
    module Validators
      # CheckFormulaNotationDrift — keeps the FormulaNotation vocabulary in
      # sync with the authoritative Plurimath model and across the concept-
      # model declaration sites:
      #
      #   1. models/concepts/FormulaNotation.lutaml (LUTAML enum)
      #   2. schemas/v3/formula.yaml $defs.formula_notation.enum
      #   3. ontologies/taxonomies/formula-notation.ttl SKOS scheme values
      #   4. Plurimath::Math::VALID_TYPES.keys (plurimath/plurimath — the
      #      authoritative notation list of the shared mathematical model)
      #
      # All four must carry the same set of notation names; any difference
      # (a notation Plurimath adds, removes or renames) fails the check.
      #
      # The example expressions under schemas/v3/examples/*formula*.yaml
      # are also parsed with Plurimath::Math.parse(expression, notation) so
      # the model's examples are known to be valid in their declared
      # notation (including the UnitsML unitsml(...) notation).
      #
      # +repo_root:+ resolves every path against an alternate checkout
      # root (hermetic fixtures); default is the gem checkout, unchanged.
      class CheckFormulaNotationDrift < Glossarist::ConceptModel::Validator
        SKOS_NS             = "http://www.w3.org/2004/02/skos/core#".freeze
        SKOS_CONCEPT_SCHEME = RDF::URI("#{SKOS_NS}ConceptScheme").freeze
        SKOS_IN_SCHEME      = RDF::URI("#{SKOS_NS}inScheme").freeze
        SKOS_PREF_LABEL     = RDF::URI("#{SKOS_NS}prefLabel").freeze

        ENUM_RE   = /^\s*enum\s+FormulaNotation\s*\{(.*?)^\}/m.freeze
        MEMBER_RE = /^[ \t]*([a-z][a-zA-Z0-9_-]*)\s*\{/.freeze
        NON_MEMBERS = %w[definition].freeze

        def initialize(repo_root: nil)
          @repo_root = repo_root
        end

        def run
          failures = []
          authoritative = plurimath_valid_types(failures)
          lutaml = lutaml_notations(failures)
          schema = schema_notations(failures)
          taxonomy = taxonomy_notations(failures)

          if authoritative
            compare("LUTAML enum", lutaml, authoritative, failures)
            compare("schemas/v3/formula.yaml", schema, authoritative, failures)
            compare("taxonomy", taxonomy, authoritative, failures)
          end

          failures.concat(example_parse_failures)

          if failures.empty?
            ok("OK: FormulaNotation matches Plurimath::Math::VALID_TYPES " \
               "(#{authoritative.length} notations) across LUTAML, schema and taxonomy; " \
               "formula examples parse")
          else
            fail_with("FAIL: #{failures.length} formula-notation drift issue(s)", failures)
          end
        end

        private

        # Authoritative list: Plurimath::Math::VALID_TYPES.keys. Loading the
        # gem is required — a missing plurimath is a failure, never a skip.
        def plurimath_valid_types(failures)
          require "plurimath"
          Plurimath::Math::VALID_TYPES.keys.map(&:to_s)
        rescue LoadError => e
          failures << "plurimath gem is not available (#{e.message}) — cannot " \
                      "verify FormulaNotation against Plurimath::Math::VALID_TYPES"
          nil
        end

        def compare(label, actual, authoritative, failures)
          return if actual.nil?

          actual = actual.to_set
          authoritative = authoritative.to_set
          missing = (authoritative - actual).to_a.sort
          extra = (actual - authoritative).to_a.sort
          return if missing.empty? && extra.empty?

          failures << "DRIFT FormulaNotation vs Plurimath (#{label}): " \
                      "missing from concept-model: #{missing.inspect} " \
                      "absent from Plurimath: #{extra.inspect}"
        end

        def lutaml_notations(failures)
          path = models_dir / "concepts/FormulaNotation.lutaml"
          unless path.file?
            failures << "missing #{path} — the FormulaNotation LUTAML enum"
            return nil
          end
          body = File.read(path)[ENUM_RE, 1]
          unless body
            failures << "#{path}: no `enum FormulaNotation { ... }` declaration"
            return nil
          end
          body.scan(MEMBER_RE).flatten.reject { |m| NON_MEMBERS.include?(m) }.to_set
        end

        def schema_notations(failures)
          path = schemas_dir / "formula.yaml"
          unless path.file?
            failures << "missing #{path} — the Formula JSON Schema"
            return nil
          end
          schema = YAML.load_file(path.to_s)
          enum = schema.dig("$defs", "formula_notation", "enum")
          unless enum.is_a?(Array)
            failures << "#{path}: missing $defs.formula_notation.enum"
            return nil
          end
          enum.map(&:to_s).to_set
        end

        def taxonomy_notations(failures)
          path = taxonomies_dir / "formula-notation.ttl"
          unless path.file?
            failures << "missing #{path} — the formulaNotation SKOS taxonomy"
            return nil
          end
          graph = RDF::Repository.new
          RDF::Reader.open(path.to_s) { |r| r.each_statement { |st| graph << st } }
          scheme = graph.query([nil, RDF.type, SKOS_CONCEPT_SCHEME]).map(&:subject)
                        .find { |s| s.to_s.end_with?("/formulaNotation") }
          unless scheme
            failures << "#{path}: no gloss:formulaNotation skos:ConceptScheme"
            return nil
          end
          values = graph.query([nil, SKOS_IN_SCHEME, scheme]).map do |soln|
            graph.query([soln.subject, SKOS_PREF_LABEL, nil]).first&.object&.to_s
          end.compact.to_set
          values
        end

        # Parse every localized expression of every formula example in its
        # declared notation through Plurimath; a parse or render failure
        # means the example is not a valid formula of that notation.
        def example_parse_failures
          failures = []
          Dir.glob("#{examples_dir}/*formula*.yaml").sort.each do |file|
            YAML.load_stream(File.read(file)).compact.each do |doc|
              next unless doc.is_a?(Hash) && doc["notation"] && doc["expression"].is_a?(Hash)

              doc["expression"].each do |lang, expr|
                next unless expr.is_a?(String)
                begin
                  formula = Plurimath::Math.parse(expr, doc["notation"].to_sym)
                  mathml = formula.to_mathml
                  unless mathml.to_s.include?("<math")
                    failures << "#{File.basename(file)}[#{doc["id"]}/#{lang}]: " \
                                "Plurimath rendered no MathML for notation #{doc["notation"].inspect}"
                  end
                rescue StandardError => e
                  failures << "#{File.basename(file)}[#{doc["id"]}/#{lang}]: " \
                              "expression does not parse as #{doc["notation"].inspect}: " \
                              "#{e.class}: #{e.message.lines.first&.strip}"
                end
              end
            end
          end
          failures
        end

        def root
          @root ||= @repo_root ? Pathname.new(@repo_root).expand_path : Repo::ROOT
        end

        def models_dir
          root / "models"
        end

        def schemas_dir
          root / "schemas/v3"
        end

        def taxonomies_dir
          root / "ontologies/taxonomies"
        end

        def examples_dir
          root / "schemas/v3/examples"
        end
      end
    end
  end
end
