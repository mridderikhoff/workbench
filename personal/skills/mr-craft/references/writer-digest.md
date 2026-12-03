# Writer digest

Read these recurring probes with the assigned packet sections before editing. The packet
governs if an entry differs. Read the relevant rule sources in the repo profile. Keep probe
ids stable and scope refine edits to the handed concern keys.

## craft

- `craft-1.1` Name folders and identifiers for their roles so the tree or call site explains them.
- `craft-1.5` Use one term per concept and keep distinct states distinct. Follow the repo profile's state vocabulary.
- `craft-1.6` Name opaque arguments, such as `{ restoreFocus: false }`. In type-checked code, give exclusive modes a typed union.
  Keep clear state and opt-in flags, state forwarding, and framework signatures.
- `craft-1.8` Spell out names. Keep abbreviations allowed by repo profile → `angular` → Angular conventions.
- `craft-1.12` Name inputs for their role, not after a global attribute such as `title` or `id`.
- `craft-2.2` Use input defaults for default-only resolvers and `computed` or getters for stored
  copies of source state. Give effects and render callbacks a clear purpose → repo profile → `angular` → signal state.
- `craft-2.12` Use early guards and at most three branch levels in TypeScript or JavaScript. Use `craft-2.10` for template boundaries.
- `craft-2.13` Read framework or platform values at the point of use rather than keeping
  copies or re-querying held elements, such as an observer entry's target.
- `craft-3.11` Group larger stylesheets into headed sections in DOM order. Put variant and state overrides
  directly after their base rule.
- `craft-3.12` Give variable text in flex or grid a shrink contract and stable frame. Keep
  full text reachable; check zero, one, many items and the longest realistic label.
- `craft-5.1` Explain a non-obvious constraint beside the operation in one or two lines.
  See `craft-5.2` for template landmarks.
- `craft-5.2` Delete comments whose meaning the code already carries. Keep template landmarks that
  help readers locate meaningful sections.
- `craft-5.4` State each rationale at its source. Where an edit might break behaviour, state the
  brief local constraint and point to that source.
- `craft-5.10` Keep a doc comment to the consumer contract, never a walk through the body
  → repo profile → `comments` → doc comments.
- `craft-6.1` Name the behaviour a test protects, not the method that implements it.
- `craft-6.2` Split unrelated test behaviours. Keep assertions that establish one behaviour together.
- `craft-6.7` Assert independent expectations or public outcomes, such as emitted values.
  A mirrored derivation or collaborator call alone does not establish the behaviour.

- `craft-2.6` TypeScript-only: use `unknown` with guards; avoid assertions and non-null escapes.

## scripts

- `correct-8.1` Report failure with a non-zero exit status after pending output flushes.
- `correct-8.2` Check HTTP status and bound unattended calls with a timeout or abort.
- `correct-8.3` Make external writes safe to rerun; keep `--dry-run` read-only.
- `correct-8.4` Validate required arguments, environment values, and files before effects.
- `correct-8.5` Keep secrets out of logs, errors, CI output, and files.
- `correct-8.6` Pass shell arguments as arrays; resolve script-relative paths from the script.

## performance and correctness

- `perf-1.2` Index repeated lookups over the same collection once when a `Map` or `Set` preserves the answer.
  See [`performance.md`](packets/performance.md) → "1. Data work".
- `perf-1.8` Recompute state-only work when its inputs change, then read the result in library
  per-item callbacks → [`performance.md`](packets/performance.md) → "1. Data work".
- `perf-2.8` In zoneless apps, attach listeners for frequent events, including bubbling
  pointer-over on containers, natively with teardown and frame scheduling. Write state only
  on change; avoid per-row comparisons against one shared signal → [`performance.md`](packets/performance.md) → "2. Reactivity".
- `perf-2.4` Bound lists that grow with user or server data. A supported volume bound passes.
  Use **verify** when volume is unknown → [`performance.md`](packets/performance.md) → "2. Reactivity".
- `perf-7.1` Name a material cost the probes miss and the input or resource that drives it.
  Verify repeated subtree work at representative volume → `schema.md` → "Wildcard rule".
- `correct-6.9` Use native controls with correct names and states; name repeated actions for their items.
- `correct-6.10` Keep focus visible and restore it to a logical target after DOM changes.
- `correct-6.11` Guard non-trivial motion; the reduced form still shows the state change.
- `correct-6.12` Keep focus, selection and control boundaries visible in forced colours.
- `correct-7.1` Name a material wrong result the probes miss, its triggering input or sequence,
  and the correct result → `schema.md` → "Wildcard rule".

Published component contracts are outside this digest. Use the repo skill hand-off in
[SKILL.md](../SKILL.md) when the repo profile lists a contract packet. Follow the test
stack and import conventions in the repo profile. Return one `applied` or `returned`
line per handed concern key. The orchestrator runs scoped gates.
