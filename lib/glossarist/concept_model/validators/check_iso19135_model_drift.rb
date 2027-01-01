# frozen_string_literal: true

require "yaml"

module Glossarist
  module ConceptModel
    module Validators
      # CheckIso19135ModelDrift — compares models/register/*.lutaml with the
      # ISO 19135:2025 conceptual model snapshot
      # (reference-docs/iso-19135-2025-model.yaml, extracted from
      # metanorma/iso-19135 sources/iso-19135-2025/models/
      # ISOCD 19135 Edition 2.xmi — packages Components, Identifiers,
      # Statuses, Relations, Proposal and appeal).
      #
      # Checks:
      #   - every snapshot class/interface has a LUTAML class in
      #     models/register, and no LUTAML class there is outside the snapshot
      #   - every snapshot enumeration has a LUTAML enum with exactly the same
      #     literals, and no LUTAML enum there is outside the snapshot
      #
      # +repo_root:+ resolves paths against an alternate checkout root
      # (hermetic fixtures); default is the gem checkout, unchanged.
      class CheckIso19135ModelDrift < Glossarist::ConceptModel::Validator
        CLASS_RE   = /^\s*class\s+([A-Za-z_][A-Za-z0-9_]*)\b/.freeze
        ENUM_RE    = /^\s*enum\s+([A-Za-z_][A-Za-z0-9_]*)\s*\{(.*?)^\}/m.freeze
        MEMBER_RE  = /^[ \t]*([a-z][a-zA-Z0-9_-]*)\s*\{/.freeze
        NON_MEMBERS = %w[definition].freeze

        def initialize(repo_root: nil)
          @repo_root = repo_root
        end

        def run
          snapshot_path = reference_docs / "iso-19135-2025-model.yaml"
          unless snapshot_path.file?
            return fail_with("FAIL: missing #{snapshot_path} — the ISO 19135:2025 model snapshot")
          end

          snap = YAML.load_file(snapshot_path.to_s)
          snap_classes = Array(snap["classes"]).map(&:to_s).to_set
          snap_enums = (snap["enumerations"] || {}).transform_values { |v| Array(v).map(&:to_s).to_set }

          models = register_models
          failures = []
          (snap_classes - models[:classes]).to_a.sort.each do |c|
            failures << "missing LUTAML class for ISO 19135:2025 class #{c}"
          end
          (models[:classes] - snap_classes).to_a.sort.each do |c|
            failures << "LUTAML class #{c} is not in the ISO 19135:2025 conceptual model"
          end
          (snap_enums.keys - models[:enums].keys).sort.each do |e|
            failures << "missing LUTAML enum for ISO 19135:2025 enumeration #{e}"
          end
          (models[:enums].keys - snap_enums.keys).sort.each do |e|
            failures << "LUTAML enum #{e} is not in the ISO 19135:2025 conceptual model"
          end
          snap_enums.each do |name, literals|
            actual = models[:enums][name]
            next if actual.nil?

            missing = (literals - actual).to_a.sort
            extra = (actual - literals).to_a.sort
            next if missing.empty? && extra.empty?

            failures << "DRIFT enum #{name}: literals missing #{missing.inspect}, unexpected #{extra.inspect}"
          end

          if failures.empty?
            ok("OK: models/register matches the ISO 19135:2025 conceptual model " \
               "(#{snap_classes.size} classes, #{snap_enums.size} enumerations)")
          else
            fail_with("FAIL: #{failures.length} ISO 19135:2025 model drift issue(s)", failures)
          end
        end

        private

        def root
          @root ||= @repo_root ? Pathname.new(@repo_root).expand_path : Repo::ROOT
        end

        def reference_docs
          root / "reference-docs"
        end

        def register_dir
          root / "models/register"
        end

        def register_models
          classes = Set.new
          enums = {}
          Dir.glob("#{register_dir}/*.lutaml").sort.each do |path|
            text = File.read(path)
            if (m = text.match(CLASS_RE))
              classes << m[1]
            end
            text.scan(ENUM_RE).each do |name, body|
              members = body.scan(MEMBER_RE).flatten
                            .reject { |x| NON_MEMBERS.include?(x) }
                            .to_set
              enums[name] = members
            end
          end
          { classes: classes, enums: enums }
        end
      end
    end
  end
end
