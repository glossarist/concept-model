# Changelog

All notable changes to the Glossarist concept-model are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

See [RELEASE_NOTES.md](RELEASE_NOTES.md) for per-release consumer impact details
and [RELEASE_PROCESS.md](RELEASE_PROCESS.md) for the release checklist.

## [Unreleased]

### Added
- `Iso19135Action` enum (models/concepts/Iso19135Action.lutaml) and the
  `iso19135Action` SKOS taxonomy (ontologies/taxonomies/iso19135-action.ttl):
  the ISO 19135:2025 clause 09 action vocabulary, enum-drift checked against
  the LUTAML enum.
- ISO 19135:2025 register framework ontology module `ontologies/register.ttl`
  (23 classes + 32 properties from Components, Identifiers, Statuses,
  Relations and Proposal and appeal; `gloss:Concept` reused), appended to the
  flattened `ontologies/glossarist.ttl`; module list and validators extended
  (core ← gloss ← units / re ← register).
- 8 SKOS taxonomies for the ISO 19135:2025 relation-type and concept-version
  status enumerations (enum drift checked against `models/register/`).
- JSON-LD context terms for all register classes and properties; SHACL shapes
  for the 23 register classes (derived from the ontology properties).
- JSON Schemas `schemas/v3/concept-version-status.yaml`,
  `schemas/v3/register-item.yaml`, `schemas/v3/register-relation.yaml` with
  example fixtures 43–45 routed by `validate-examples`.
- `unitsml_expression` on `Unit` and `QuantityKind` (LUTAML models,
  schemas/v3/unit.yaml and quantity.yaml, `gloss:unitsmlExpression` in
  ontologies/units.ttl + flattened glossarist.ttl, JSON-LD context, SHACL
  paths and packaged shapes): the UnitsML `unitsml(...)` AsciiUnits
  expression (unitsml/unitsml). Examples
  schemas/v3/examples/41-unit-newton-unitsml.yaml and
  42-quantity-kind-force-unitsml.yaml; `check-unitsdb-alignment` parses
  every `unitsml_expression` fixture through Plurimath's `unitsml` notation.
- ISO 19135:2025 register framework model under `models/register/` — the
  conceptual model packages Components (Register, RegisterItemClass,
  RegisterItem, Concept, ConceptVersion, Change), Identifiers, Statuses
  (ConceptVersionStatus with validity/publication/redaction/deletion
  dimensions), Relations (Relation + the four relation types and their
  enumerations) and Proposal and appeal (Proposal, Appeal), taken from
  metanorma/iso-19135 `sources/iso-19135-2025/models/ISOCD 19135 Edition 2.xmi`.
- `reference-docs/iso-19135-2025-model.yaml` — snapshot of the ISO 19135:2025
  conceptual model classes and enumerations.
- `exe/check-iso19135-model-drift` validator (Makefile + CI): compares
  `models/register/` classes and enumeration literals against the snapshot
  and fails on any drift.
- `reference-docs/unitsdb-2025-model.yaml` — snapshot of the unitsdb schema
  entities and their properties (unitsml/unitsdb 2.3.0).
- `exe/check-unitsdb-alignment` validator (Makefile + CI): compares the
  unitsdb schema properties with `models/units/*.lutaml` through an explicit
  projection/deferral table and fails on an unprojected drift field.
- `FormulaNotation` enum (models/concepts/FormulaNotation.lutaml) whose members
  are exactly `Plurimath::Math::VALID_TYPES.keys` — the Plurimath authoritative
  notation vocabulary, including the UnitsML `unitsml` notation.
- `schemas/v3/formula.yaml` JSON Schema and `schemas/v3/examples/20-formula.yaml`
  (LaTeX, AsciiMath and UnitsML examples); `validate-examples` validates formula
  documents against it.
- `formula-notation` SKOS taxonomy (`gloss:formulaNotation`), wired to the
  `FormulaShape` SHACL `skos:notation` path via `sh:valuesFrom`.
- `exe/check-formula-notation-drift` validator: compares the LUTAML enum,
  the formula schema enum and the taxonomy against
  `Plurimath::Math::VALID_TYPES`, and parses every formula example
  expression through Plurimath in its declared notation.
- `plurimath` development dependency for the drift validator.

### Changed
- `Formula.expression` is a `LocalizedStringMap` (matching the example,
  glossarist-ruby and concept-browser) and `Formula.notation` is typed
  `FormulaNotation` instead of a free string.
- `gloss:Formula` / `gloss:expression` / `gloss:latexForm` comments document
  the Plurimath notation model (ontology + flattened combination + shapes
  regenerated).

## [3.3.0] - 2026-12-17

### Changed
- **BREAKING**: Removed the legacy partitive member-link predicate
  `gloss:hasPartitive` from the ontology, JSON-LD context and generated
  shapes. `gloss:hasMember` is the single wire name for any n-ary
  relation member (partitive and generic).
- Split `glossarist.ttl` into core + gloss modules.
- Corrected `caption` / `altText` / `description` OWL ranges to
  `xsd:string`.
- Closed the remaining OWL-vs-SHACL divergences in the partitive
  lineage.

### Added
- Recognized-entity module `re`: `gloss:RecognizedEntity`,
  `gloss:Attestation`, their SHACL shapes, the standalone
  `dist/re-shacl.ttl` slice, `dist/re.schema.json` and LUTAML models.
- Units/quantity model and units module; UnitsDB fields (composition,
  conversions, scales, unit systems, equivalence classes) and the
  `QuantityType` taxonomy.
- Agent/contributor machinery in core.
- SSOT-driven SHACL shapes generation, packaging and validation
  harness.
- Live one-way dependency check and taxonomy-only enum drift check in
  the validator suite.

## [3.2.0] - 2026-10-28

### Changed
- **BREAKING**: Replaced flat `Multiplicity` enum (5 values) with
  MECE decomposition into `PartitivePresence` (2 values: required,
  optional) and `PartitiveCount` (3 values: exactly_one, at_least_one,
  multiple). Each partitive now carries `presence` + `count` fields.
  6 combinations, 5 valid (optional + at_least_one collapses to
  optional_multiple and is rejected by the schema).
- **BREAKING**: PartitiveMember no longer has `multiplicity` field.
  See docs/design/partitive-relation.md for the new model.
- **BREAKING**: ISO 704:2022 correction — multiplicity + `is_delimiting`
  replaces TypeSharedPlurality + MemberCertainty.
- Renamed `at_least_one` to `compulsory_at_least_one` for clarity.
- Redesigned PartitiveHyperedge as PartitiveRelation (ISO terminology)
  with ExternalConcept support.

### Added
- `PartitivePresence` and `PartitiveCount` LUTAML enums.
- New SKOS taxonomies `partitive-presence` and `partitive-count`.
- `gloss:presence` and `gloss:count` ontology properties.
- Negative example 10: invalid `optional + at_least_one` combination.
- Examples 30, 31, 32 updated to use presence/count instead of
  multiplicity.
- GenericRelation, per-file relation storage and definition types.
- GenericMember `characteristic` field (ISO 704:2022 §5.5.4.2.1).
- ISO 704:2022 / 10241-1 / 12620 coverage (phases 1–3); extensional
  definition completeness check.
- Unified inline mention syntax; ConceptRef external + ellipsis forms.

### Removed
- `Multiplicity` LUTAML enum (replaced by PartitivePresence +
  PartitiveCount).
- `gloss:multiplicity` ontology property.
- `ontologies/taxonomies/multiplicity.ttl` (replaced by
  partitive-presence.ttl + partitive-count.ttl).

## [3.1.1] - 2026-07-23

### Added
- PartitiveHyperedge model for one-to-many partitive decompositions.
- Pure-Ruby validator suite replacing the Python validators.
- L10N-ified hyperedge + related content in schema.
- `sourced_from` in the ontology, SHACL and remaining schemas.

### Fixed
- `sourced_from` citations must include locality.
- Duplicate `description` key on V2 `DetailedDefinition.examples`.
- CI documentation workflow generates docs per schema file.

## [3.1.0] - 2026-07-05

Additive release: new classes, properties, shapes and examples. See
RELEASE_NOTES.md for the full consumer impact list.

### Added
- `gloss:DatasetRegister`, `gloss:Section`, and the hierarchy
  properties (`hasSection`, transitive `hasChildSection`, inverse
  `hasParentSection`).
- Non-verbal entity hierarchy: `gloss:NonVerbalEntity`,
  `gloss:SharedNonVerbalEntity`, `gloss:Figure`, `gloss:Table`,
  `gloss:Formula`, `gloss:FigureImage`.
- `gloss:DesignationRelationship` (ISO 10241-1 §5.4.2), `ConceptSource#id`
  for inline cite mentions, annotations, and 52 relationship types.
- Bibliography dataset model (V3 dataset syntax) and canonical
  `prefixes.ttl` (SSOT for prefix bindings).
- SHACL shapes: `DatasetRegisterShape`, `SectionShape`, K1–K4
  non-verbal shapes, image refs, section cascading.

## [3.0.0] - 2026-06-01

### Added
- Initial v3 release: LUTAML model, OWL ontology, SKOS taxonomies, JSON
  Schema and SHACL shapes for the Glossarist concept model (v2 schemas
  and examples retained).

## Earlier v2 changes
- PartitiveHyperedge renamed to PartitiveRelation (ISO terminology).
- Per-partitive MemberCertainty, TypeSharedPlurality, etc.
- ExternalConcept, provides/provided_by, criterion field.
- See git log for full history.
