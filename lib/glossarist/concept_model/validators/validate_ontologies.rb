# frozen_string_literal: true

require "pathname"
require "rdf/turtle"

module Glossarist
  module ConceptModel
    module Validators
      # ValidateOntologies — three passes:
      #   1. Per-file Turtle parse — every .ttl must parse.
      #   2. Cross-file sh:targetClass integrity — every sh:targetClass
      #      gloss:X must resolve to an owl:Class gloss:X somewhere.
      #   3. Module-split integrity — the ontology modules
      #      (core → gloss → units / re → register, dependency order) with a ONE-WAY
      #      dependency chain: a module must not reference any term
      #      defined by a LATER module (core references neither gloss
      #      nor units; gloss does not reference units).
      #      And ontologies/glossarist.ttl (the flattened combination that
      #      single-file consumers fetch) must stay equal to the union of
      #      all modules, modulo the per-module OWL ontology-header
      #      triples.
      #
      # +repo_root:+ resolves every path against an alternate checkout
      # root (hermetic fixtures); default is the gem checkout, unchanged.
      class ValidateOntologies < Glossarist::ConceptModel::Validator
        GLOSS_PREFIX = "https://www.glossarist.org/ontologies/".freeze
        SHACL_TARGET_CLASS = RDF::URI("http://www.w3.org/ns/shacl#targetClass").freeze
        OWL_ONTOLOGY = RDF::URI("http://www.w3.org/2002/07/owl#Ontology").freeze

        # Term-declaration types: a subject with one of these types in a
        # module file is a term DEFINED by that module (as opposed to
        # merely referenced).
        DECLARATION_TYPES = %w[
          http://www.w3.org/2002/07/owl#Class
          http://www.w3.org/2002/07/owl#ObjectProperty
          http://www.w3.org/2002/07/owl#DatatypeProperty
          http://www.w3.org/2002/07/owl#TransitiveProperty
        ].map { |u| RDF::URI(u) }.freeze

        # Module files in dependency order (mirrors Repo::MODULE_ONTOLOGIES).
        MODULE_FILENAMES = %w[core.ttl gloss.ttl units.ttl re.ttl register.ttl].freeze

        def initialize(repo_root: nil)
          @repo_root = repo_root
        end

        def run
          ttl_files = Dir.glob("#{ontologies_dir}/**/*.ttl").sort

          parse_failures = parse_each(ttl_files)
          cross_failures = cross_check_target_classes(ttl_files)
          module_failures = parse_failures.empty? ? module_split_failures : []

          details = []
          unless parse_failures.empty?
            details << "Parse errors:"
            details.concat(parse_failures.map { |p, e| "  #{p}: #{e}" })
          end
          unless cross_failures.empty?
            details << "Cross-reference errors:"
            details.concat(cross_failures.map { |e| "  #{e}" })
          end
          unless module_failures.empty?
            details << "Module-split errors:"
            details.concat(module_failures.map { |e| "  #{e}" })
          end

          if details.empty?
            ok("OK: #{ttl_files.length} Turtle files parse, all sh:targetClass resolve, " \
               "core/gloss/units/re/register module split intact (one-way dependency, combined = union)")
          else
            fail_with(
              "FAIL: #{parse_failures.length + cross_failures.length + module_failures.length} ontology errors",
              details,
            )
          end
        end

        private

        def parse_each(ttl_files)
          failures = []
          ttl_files.each do |path|
            repo = RDF::Repository.new
            RDF::Reader.open(path) { |r| r.each_statement { |s| repo << s } }
          rescue => e
            failures << [path, e.message]
          end
          failures
        end

        def cross_check_target_classes(ttl_files)
          merged = RDF::Repository.new
          ttl_files.each do |path|
            RDF::Reader.open(path) { |r| r.each_statement { |s| merged << s } }
          end

          defined_classes = merged
            .query([nil, RDF.type, RDF::URI("http://www.w3.org/2002/07/owl#Class")])
            .map(&:subject).to_set

          failures = []
          merged.query([nil, SHACL_TARGET_CLASS, nil]).each do |stmt|
            target = stmt.object
            next unless target.to_s.start_with?(GLOSS_PREFIX)
            next if defined_classes.include?(target)
            failures << "sh:targetClass points at undefined class: #{target}"
          end
          failures
        end

        # ── Module-split integrity ──────────────────────────────────────

        def module_split_failures
          modules = module_files.map { |p| read_graph(p.to_s) }
          combined = read_graph(ontology_file.to_s)

          dependency_failures(modules) + union_failures(modules, combined)
        end

        # The dependency arrows point one way through the module chain
        # (Repo::MODULE_ONTOLOGIES order): a module must not reference
        # any term defined by a LATER module. gloss imports core, units
        # imports core; neither core nor gloss may reach into a module
        # that depends on them.
        def dependency_failures(modules)
          failures = []
          modules.each_with_index do |mod, i|
            # defined_terms returns a Set; flat_map would nest those sets
            # (Array#flatten skips Set elements), silently disabling the
            # check — merge into one Set instead.
            later_terms = modules[(i + 1)..].each_with_object(Set.new) do |m, acc|
              acc.merge(defined_terms(m))
            end
            mod.each_statement do |st|
              next unless st.object.uri?
              next unless st.object.to_s.start_with?(GLOSS_PREFIX)
              next unless later_terms.include?(st.object.to_s)
              failures << "#{module_names[i]} must not reference later-module term " \
                          "<#{st.object}> (object of #{st.predicate})"
            end
          end
          failures
        end

        def module_names
          @module_names ||= module_files.map(&:basename)
        end

        # The flattened combined artifact must stay equal to the union of
        # the modules, modulo the per-module ontology-header triples.
        def union_failures(modules, combined)
          union = RDF::Repository.new
          modules.each { |m| strip_ontology_headers(m) { |st| union << st } }

          combined_rows = canonical_rows(strip_ontology_headers(combined))
          union_rows = canonical_rows(union)

          only_combined = combined_rows - union_rows
          only_modules = union_rows - combined_rows

          if only_combined.empty? && only_modules.empty?
            []
          else
            failures = ["#{ontology_file.basename} is not the union of " \
                        "#{module_names.join(' + ')} " \
                        "(ontology headers excluded):"]
            only_combined.first(10).each { |row| failures << "only in combined: #{row}" }
            only_modules.first(10).each { |row| failures << "only in modules: #{row}" }
            failures << "… #{only_combined.length - 10} more" if only_combined.length > 10
            failures << "… #{only_modules.length - 10} more" if only_modules.length > 10
            failures
          end
        end

        # IRIs (in the gloss namespace) that a module graph declares.
        def defined_terms(repo)
          DECLARATION_TYPES.flat_map { |type|
            repo.query([nil, RDF.type, type]).map { |st| st.subject.to_s }
          }.to_set
        end

        def strip_ontology_headers(repo)
          ontologies = repo.query([nil, RDF.type, OWL_ONTOLOGY]).map(&:subject).to_set
          if block_given?
            repo.each_statement { |st| yield st unless ontologies.include?(st.subject) }
          else
            filtered = RDF::Repository.new
            repo.each_statement { |st| filtered << st unless ontologies.include?(st.subject) }
            filtered
          end
        end

        # Blank-node-blind canonical form of a graph: every bnode is
        # replaced by a structural signature (fixpoint over its outgoing
        # (predicate, object) pairs), so graphs are compared by content,
        # not by parse-generated node labels.
        def canonical_rows(repo)
          stmts = repo.statements
          bnodes = Set.new
          stmts.each do |st|
            bnodes << st.subject if st.subject.node?
            bnodes << st.object if st.object.node?
          end

          signatures = bnodes.to_h { |b| [b, ""] }
          (bnodes.length + 1).times do
            next_signatures = {}
            bnodes.each do |b|
              parts = repo.query([b, nil, nil]).map do |st|
                obj = st.object.node? ? "bnode(#{signatures[st.object]})" : st.object.to_s
                "#{st.predicate} #{obj}"
              end
              next_signatures[b] = parts.sort.join(" | ")
            end
            break if next_signatures == signatures
            signatures = next_signatures
          end

          stmts.map do |st|
            subject = st.subject.node? ? "bnode(#{signatures[st.subject]})" : st.subject.to_s
            object = st.object.node? ? "bnode(#{signatures[st.object]})" : st.object.to_s
            "#{subject} #{st.predicate} #{object}"
          end.sort
        end

        def read_graph(path)
          repo = RDF::Repository.new
          RDF::Reader.open(path) { |r| r.each_statement { |s| repo << s } }
          repo
        end

        # Fixture root for hermetic runs; the gem checkout by default.
        def root
          @root ||= @repo_root ? Pathname.new(@repo_root).expand_path : Repo::ROOT
        end

        def ontologies_dir
          root / "ontologies"
        end

        def ontology_file
          ontologies_dir / "glossarist.ttl"
        end

        def module_files
          @module_files ||= MODULE_FILENAMES.map { |f| ontologies_dir / f }
        end
      end
    end
  end
end
