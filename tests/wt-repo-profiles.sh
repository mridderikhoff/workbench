#!/usr/bin/env bash
# Isolated profile exercise; git fixtures and service stubs stay in $S.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$(mktemp -d "${TMPDIR:-/tmp}/wt-profiles.XXXXXX")
trap 'rm -rf -- "$S"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$S/cl-strategy" "$S/cl-system" "$S/home" "$S/bin" "$S/state" "$S/units"
for repo in cl-strategy cl-system; do
  git init -q -b develop "$S/$repo"
  git -C "$S/$repo" config user.name Fixture
  git -C "$S/$repo" config user.email fixture@example.test
  printf '.claude/\n' >"$S/$repo/.gitignore"
done
printf 'strategy\n' >"$S/cl-strategy/README.md"
mkdir -p "$S/cl-strategy/apps/ui"
touch "$S/cl-strategy/apps/ui/pnpm-lock.yaml"
git -C "$S/cl-strategy" add .
git -C "$S/cl-strategy" commit -qm base
mkdir -p "$S/cl-system/scripts" "$S/profiles"
cat >"$S/profiles/cl-system.json" <<'PROFILE'
{
  "name": "cl-system",
  "checkout": "REPLACE_CHECKOUT",
  "baseBranch": "develop",
  "deps": ["."],
  "nodeModules": ".",
  "backend": false,
  "nxSharedCache": true,
  "defaultApps": ["system-docs"],
  "apps": {
    "system-docs": {
      "label": "Docs",
      "portBase": 5176,
      "cwd": ".",
      "command": "bash {profileDir}/cl-system/serve-docs.sh --port {port}",
      "urlPath": "/",
      "backend": false
    }
  },
  "gates": "bash {profileDir}/profile-gates.sh"
}
PROFILE
sed -i "s|REPLACE_CHECKOUT|$S/cl-system|" "$S/profiles/cl-system.json"
cat >"$S/profiles/profile-gates.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$PWD" >"$FIXTURE/gate-cwd"
printf '%s\n' "$@" >"$FIXTURE/gate-args"
printf '%s\n' "${NX_CACHE_DIRECTORY:-}" >"$FIXTURE/gate-cache"
printf 'fixture gate output\n'
exit "${GATE_EXIT:-0}"
STUB
chmod +x "$S/profiles/profile-gates.sh"
touch "$S/cl-system/pnpm-lock.yaml"
printf '#!/usr/bin/env bash\n' >"$S/cl-system/scripts/wt-serve-docs.sh"
git -C "$S/cl-system" add .
git -C "$S/cl-system" commit -qm base

cat >"$S/bin/pnpm" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$PWD" >>"$FIXTURE/pnpm-cwds"
mkdir -p node_modules
STUB
cat >"$S/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  *is-active*) echo inactive ;;
  *show*) printf 'LoadState=not-found\nActiveState=inactive\n' ;;
esac
STUB
cat >"$S/bin/journalctl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@"
STUB
cat >"$S/bin/qa-stack" <<'STUB'
#!/usr/bin/env bash
case "${1:-}" in
  health) printf '{"overall":"unknown","services":{}}\n' ;;
  *) echo "unexpected qa-stack call: $*" >&2; exit 7 ;;
esac
STUB
chmod +x "$S/bin/"*
export FIXTURE="$S" HOME="$S/home" TMPDIR="$S" PATH="$S/bin:$PATH"
export WT_REPOS="$S/cl-strategy:$S/cl-system" WT_PROFILE_DIR="$S/profiles" WT_STATE_DIR="$S/state"
export QA_UNIT_DIR="$S/units" WT_QA_STACK_BIN="$S/bin/qa-stack"
export WT_DRY_RUN=1 WT_STUB_PORTS='' OVERSEER_CONFIG_FILE="$S/no-runtime.env"

for script in "$ROOT/personal/config/wt/profiles/cl-system/"*.sh; do
  bash -n "$script" || fail "moved script failed bash -n: $script"
done
mkdir -p "$S/profiles/ignored-directory"
[ "$(python3 "$ROOT/bin/wt-profile.py" "$S/cl-system" name 2>"$S/warning")" = cl-system ] || fail 'profile directory affected selection'
[ ! -s "$S/warning" ] || fail 'profile subdirectory caused a warning'
python3 - "$ROOT/bin/wt-profile.py" "$S/profiles/cl-system.json" "$S/gates-validation.json" <<'PY' || fail 'unsafe gates command was accepted'
import importlib.util, json, pathlib, sys
spec = importlib.util.spec_from_file_location('wt_profile', sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
original = json.loads(pathlib.Path(sys.argv[2]).read_text())
for invalid in ('bash bad\\path', 'bash "quoted"', "bash 'quoted'", 'bash first\nsecond'):
    data = dict(original, gates=invalid)
    path = pathlib.Path(sys.argv[3])
    path.write_text(json.dumps(data))
    try:
        module.read_profile(path)
    except ValueError:
        continue
    raise AssertionError(f'accepted unsafe gates command: {invalid!r}')
PY

# Profiles select real main checkouts, and can supply the known repo list.
ln -s "$S/cl-system" "$S/system-link"
python3 - "$S/profiles/cl-system.json" "$S/system-link" <<'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path))
data['checkout'] = sys.argv[2]
with open(path, 'w') as stream: json.dump(data, stream)
PY
[ "$(python3 "$ROOT/bin/wt-profile.py" "$S/cl-system" name)" = cl-system ] || fail 'symlinked checkout did not match realpath'
[ "$(python3 "$ROOT/bin/wt-profile.py" "$S/system-link" name)" = cl-system ] || fail 'symlink checkout path did not match'
unset WT_REPOS
[ "$(python3 "$ROOT/bin/wt-profile.py" / known)" = "$S/cl-system" ] || fail 'known repo was not derived from profile'
(cd "$S/home" && "$ROOT/bin/wt" new derived-feature >"$S/out") || fail 'derived known repo context failed'
[ -d "$S/cl-system/.claude/worktrees/derived-feature" ] || fail 'derived context chose wrong repo'
export WT_REPOS="$S/cl-strategy:$S/cl-system"
mkdir -p "$S/missing-profiles"
[ "$(WT_PROFILE_DIR="$S/missing-profiles" python3 "$ROOT/bin/wt-profile.py" "$S/cl-strategy" name)" = cl-strategy ] || fail 'missing profile directory lost fallback'
cp "$S/profiles/cl-system.json" "$S/profiles/duplicate.json"
if python3 "$ROOT/bin/wt-profile.py" "$S/cl-system" name >"$S/out" 2>&1; then fail 'duplicate profile accepted'; fi
grep -Fq 'cl-system.json and ' "$S/out" || fail 'duplicate error omitted both files'
if (cd "$S/home" && "$ROOT/bin/wt" list >"$S/out" 2>"$S/error"); then fail 'wt accepted duplicate profile'; fi
grep -Fq 'cl-system.json and ' "$S/error" || fail 'wt duplicate error omitted both files'
[ ! -s "$S/out" ] || fail 'wt printed output despite duplicate profiles'
rm "$S/profiles/duplicate.json"
python3 - "$S/profiles/cl-system.json" "$S/profiles/duplicate.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
data['name'] = 'other-docs'
with open(sys.argv[2], 'w') as stream: json.dump(data, stream)
PY
if python3 "$ROOT/bin/wt-profile.py" "$S/cl-system" name >"$S/out" 2>&1; then fail 'duplicate checkout accepted'; fi
grep -Fq 'cl-system.json and ' "$S/out" || fail 'duplicate checkout error omitted both files'
rm "$S/profiles/duplicate.json"
printf '{invalid json\n' >"$S/profiles/invalid.json"
[ "$(python3 "$ROOT/bin/wt-profile.py" "$S/cl-system" name 2>"$S/warning")" = cl-system ] || fail 'invalid profile blocked valid profile'
grep -Fq 'invalid.json' "$S/warning" || fail 'invalid profile warning omitted file'
rm "$S/profiles/invalid.json"

# Current-repo commands use the matching checkout; outside either repo uses the first known one.
(cd "$S/cl-strategy" && "$ROOT/bin/wt" new strategy-feature >"$S/out") || fail 'strategy context failed'
[ -d "$S/cl-strategy/.claude/worktrees/strategy-feature" ] || fail 'strategy worktree in wrong repo'
(cd "$S/cl-system" && "$ROOT/bin/wt" new docs-feature >"$S/out") || fail 'profile context failed'
mkdir -p "$S/linkbin" && ln -s "$ROOT/bin/wt" "$S/linkbin/wt" && ln -s "$ROOT/bin/overseer-env.sh" "$S/linkbin/overseer-env.sh"
(cd "$S/cl-system" && "$S/linkbin/wt" list >/dev/null) || fail 'wt run through a symlink cannot find wt-profile.py'
docs_tree="$S/cl-system/.claude/worktrees/docs-feature"
[ -d "$docs_tree" ] || fail 'profile worktree in wrong repo'
(cd "$docs_tree/scripts" && source "$ROOT/personal/config/wt/profiles/cl-system/nx-env.sh" &&
  [ "$wt_root" = "$docs_tree" ]) || fail 'moved Nx environment did not use current worktree root'
if (cd "$S/home" && source "$ROOT/personal/config/wt/profiles/cl-system/nx-env.sh") >"$S/out" 2>"$S/error"; then
  fail 'moved Nx environment accepted a non-Git cwd'
fi
grep -Fq 'current directory is not inside a Git worktree' "$S/error" || fail 'moved Nx environment failure was unclear'
(cd "$docs_tree" && "$ROOT/bin/wt" new nested-feature >"$S/out") || fail 'profile worktree context failed'
[ -d "$S/cl-system/.claude/worktrees/nested-feature" ] || fail 'nested profile context used wrong repo'
(cd "$S/home" && "$ROOT/bin/wt" new fallback-feature >"$S/out") || fail 'HOME-like context failed'
[ -d "$S/cl-strategy/.claude/worktrees/fallback-feature" ] || fail 'HOME-like context used wrong repo'

# A repository file has no effect on user profile selection.
mkdir -p "$S/cl-system/.workbench"
printf '{"name":"stray"}\n' >"$S/cl-system/.workbench/wt.json"
(cd "$S/cl-system" && "$ROOT/bin/wt" list >/dev/null) || fail 'stray repository profile was read'
[ "$(python3 "$ROOT/bin/wt-profile.py" "$S/cl-system" name)" = cl-system ] || fail 'stray repository profile changed selection'

# Branch lookup crosses known repos and installs from the profile's root workspace.
(cd "$S/home" && "$ROOT/bin/wt" deps docs-feature >"$S/out") || fail 'profile deps failed'
[ "$(cat "$S/pnpm-cwds" 2>/dev/null)" = "$docs_tree" ] || fail 'pnpm did not run in profile root'
[ -d "$docs_tree/node_modules" ] || fail 'profile node_modules missing'

# A backend-free app can use slot 6 with no QA runtime tree.
(cd "$S/home" && "$ROOT/bin/wt" serve docs-feature >"$S/out") || fail 'profile serve failed'
unit="$S/units/cl-strategy-serve-6-system-docs.service"
record="$S/state/wt-serve/slot-6"
command_script="$S/state/wt-serve/command-6-system-docs.sh"
[ -f "$unit" ] || fail 'profile unit missing or wrong slot'
[ -f "$record" ] || fail 'profile slot record missing'
grep -Fqx "WorkingDirectory=$docs_tree/." "$unit" || fail 'profile unit working directory wrong'
grep -Fq "bash $S/profiles/cl-system/serve-docs.sh --port 5236" "$command_script" || fail 'profileDir did not expand in command script'
grep -Fq "NX_CACHE_DIRECTORY=$S/home/.cache/wt-nx/cl-system/cache" "$unit" || fail 'shared Nx cache missing'
! grep -Fq 'NX_WORKSPACE_DATA_DIRECTORY' "$unit" || fail 'serve unit must keep Nx workspace data per tree'
grep -Fqx 'repo=cl-system' "$record" || fail 'slot record lost repo'

# Direct gates resolve the profile from a nested cwd and pass through status and output.
mkdir -p "$docs_tree/nested"
(cd "$docs_tree/nested" && "$ROOT/bin/wt" gates system-docs --include 'a path' >"$S/out") || fail 'profile gates failed'
grep -Fqx 'fixture gate output' "$S/out" || fail 'profile gate output was not streamed'
[ "$(cat "$S/gate-cwd")" = "$docs_tree" ] || fail 'profile gates ran outside the worktree root'
[ "$(cat "$S/gate-args")" = "$(printf 'system-docs\n--include\na path')" ] || fail 'profile gate arguments changed'
[ "$(cat "$S/gate-cache")" = "$S/home/.cache/wt-nx/cl-system/cache" ] || fail 'profile gates missed shared cache'
if (cd "$docs_tree/nested" && GATE_EXIT=23 "$ROOT/bin/wt" gates failure >"$S/out"); then
  fail 'profile gate exit code was lost'
else
  [ "$?" = 23 ] || fail 'profile gate exit code changed'
fi
(cd "$S/cl-system" && "$ROOT/bin/wt" verify docs-feature verify-argument >"$S/out") || fail 'verify profile gates failed'
[ "$(cat "$S/gate-cwd")" = "$docs_tree" ] || fail 'verify gates ran outside the worktree root'
[ "$(cat "$S/gate-args")" = verify-argument ] || fail 'verify did not use profile gates'

# The unprofiled cl-strategy worktree retains its in-repository gate script.
strategy_tree="$S/cl-strategy/.claude/worktrees/strategy-feature"
mkdir -p "$strategy_tree/scripts" "$strategy_tree/nested"
cat >"$strategy_tree/scripts/run-gates.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$PWD" >"$FIXTURE/fallback-cwd"
printf '%s\n' "$@" >"$FIXTURE/fallback-args"
STUB
chmod +x "$strategy_tree/scripts/run-gates.sh"
(cd "$strategy_tree/nested" && "$ROOT/bin/wt" gates fallback --include=one >"$S/out") || fail 'unprofiled gates failed'
[ "$(cat "$S/fallback-cwd")" = "$strategy_tree" ] || fail 'unprofiled gates ran outside the root'
[ "$(cat "$S/fallback-args")" = "$(printf 'fallback\n--include=one')" ] || fail 'unprofiled gate arguments changed'

if (cd "$S/home" && "$ROOT/bin/wt" serve docs-feature ri >"$S/out" 2>&1); then
  fail 'foreign app was accepted'
fi
grep -Fq 'cl-system' "$S/out" || fail 'foreign app error did not name repo'
grep -Fq 'system-docs' "$S/out" || fail 'foreign app error did not list available apps'

(cd "$S/home" && "$ROOT/bin/wt" status --json >"$S/status.json") || fail 'status failed'
python3 - "$S/status.json" "$docs_tree" <<'PY' || fail 'profile status item wrong'
import json, sys
data = json.load(open(sys.argv[1], encoding='utf-8'))
slot = next(item for item in data['slots'] if item['branch'] == 'docs-feature')
app, = slot['apps']
assert slot['slot'] == 6 and slot['repo'] == 'cl-system'
assert slot['worktree'] == sys.argv[2]
assert app['app'] == 'system-docs' and app['label'] == 'Docs'
assert app['backend'] is False and app['port'] == 5236
assert app['url'] == 'http://docs-feature.localhost:5236/'
assert not slot.get('error'), slot.get('error')
PY

(cd "$S/home" && "$ROOT/bin/wt" serve --stop docs-feature >"$S/out") || fail 'stop outside repos failed'
[ ! -e "$record" ] || fail 'stop kept profile slot record'
[ ! -e "$unit" ] || fail 'stop kept profile unit'

# WT_MAIN_CHECKOUT changes context, while QA discovery still searches known repos.
mkdir -p "$S/third-repo"
git init -q -b develop "$S/third-repo"
git -C "$S/third-repo" config user.name Fixture
git -C "$S/third-repo" config user.email fixture@example.test
printf 'third\n' >"$S/third-repo/README.md"
git -C "$S/third-repo" add .
git -C "$S/third-repo" commit -qm base
git -C "$S/cl-strategy" worktree add -q -b qa-fixture "$S/qa-tree" develop
touch "$S/qa-tree/.wt-qa-runtime"
printf '1\n' >"$S/qa-tree/.port-offset"
(cd "$S/home" && WT_MAIN_CHECKOUT="$S/third-repo" "$ROOT/bin/wt" status --json >"$S/status.json") || fail 'QA tree lookup with third repo context failed'
python3 - "$S/status.json" "$S/qa-tree" <<'PY' || fail 'QA tree was hidden by WT_MAIN_CHECKOUT'
import json, sys
assert json.load(open(sys.argv[1]))['backend']['tree'] == sys.argv[2]
PY

# The built-in profile keeps its apps/ui dependency location and unit bytes.
strategy_tree="$S/cl-strategy/.claude/worktrees/strategy-feature"
(cd "$S/home" && "$ROOT/bin/wt" serve strategy-feature cui-docs >"$S/out") || fail 'built-in serve failed'
grep -Fq "install frontend dependencies in $strategy_tree/apps/ui" "$S/out" || fail 'built-in serve checked the wrong node_modules'
unit="$S/units/cl-strategy-serve-6-cui-docs.service"
record="$S/state/wt-serve/slot-6"
[ -f "$unit" ] || fail 'built-in unit missing'
grep -Fqx 'apps=cui-docs' "$record" || fail 'built-in slot app name was not stored'
grep -Fqx 'units=cui-docs' "$record" || fail 'built-in slot unit name was not stored'
unit_env_path="$HOME/.local/share/fnm/aliases/default/bin:$HOME/.local/bin:$HOME/.local/share/pnpm:/usr/local/bin:/usr/bin:/bin"
cat >"$S/expected-builtin.service" <<EOF_UNIT
[Unit]
Description=cl-strategy task frontend 6 cui-docs
StartLimitIntervalSec=300
StartLimitBurst=5

[Service]
Type=simple
WorkingDirectory=$strategy_tree/apps/ui
EnvironmentFile=-$OVERSEER_CONFIG_FILE
Environment="OVERSEER_CONFIG_FILE=$OVERSEER_CONFIG_FILE"
Environment="PATH=$unit_env_path"
Environment="PNPM_HOME=$HOME/.local/share/pnpm"
Environment=NX_DAEMON=false
ExecStart=/usr/bin/env bash -lc 'cd $strategy_tree/apps/ui && pnpm exec nx serve cui-docs --port 5235'
Restart=on-failure
RestartSec=5
KillMode=control-group
TimeoutStartSec=300

[Install]
WantedBy=default.target
EOF_UNIT
cmp -s "$S/expected-builtin.service" "$unit" || {
  diff -u "$S/expected-builtin.service" "$unit" >&2 || true
  fail 'built-in unit changed'
}
cp "$unit" "$S/unit-without-profile.service"
(cd "$S/home" && WT_DRY_RUN=0 "$ROOT/bin/wt" serve strategy-feature cui-docs >"$S/out") || fail 'built-in serve dependency install failed'
[ "$(tail -n 1 "$S/pnpm-cwds")" = "$strategy_tree/apps/ui" ] || fail 'built-in serve installed the wrong workspace'
[ "$(wc -l <"$S/pnpm-cwds")" = 2 ] || fail 'built-in serve installed extra workspaces'
rmdir "$strategy_tree/apps/ui/node_modules"
(cd "$S/home" && "$ROOT/bin/wt" serve --stop strategy-feature >"$S/out") || fail 'built-in CUI docs stop failed'
(cd "$S/home" && "$ROOT/bin/wt" serve strategy-feature ri strategy >"$S/out") || fail 'built-in backend apps failed'
for app in ri strategy; do
  case "$app" in ri) port=5194 ;; strategy) port=5193 ;; esac
  cat >"$S/expected-$app.service" <<EOF_UNIT
[Unit]
Description=cl-strategy task frontend 2 $app
StartLimitIntervalSec=300
StartLimitBurst=5

[Service]
Type=simple
WorkingDirectory=$strategy_tree/apps/ui
EnvironmentFile=-$OVERSEER_CONFIG_FILE
Environment="OVERSEER_CONFIG_FILE=$OVERSEER_CONFIG_FILE"
Environment="PATH=$unit_env_path"
Environment="PNPM_HOME=$HOME/.local/share/pnpm"
Environment=NX_DAEMON=false
ExecStart=/usr/bin/env bash -lc 'cd $strategy_tree/apps/ui && CI=true PORT_OFFSET=1 pnpm exec nx serve $app --port $port'
Restart=on-failure
RestartSec=5
KillMode=control-group
TimeoutStartSec=300

[Install]
WantedBy=default.target
EOF_UNIT
  cmp -s "$S/expected-$app.service" "$S/units/cl-strategy-serve-2-$app.service" || fail "$app built-in unit bytes changed"
done
(cd "$S/home" && "$ROOT/bin/wt" serve --stop strategy-feature >"$S/out") || fail 'built-in backend apps stop failed'
python3 - "$ROOT/personal/config/wt/profiles/cl-strategy.json" "$S/profiles/cl-strategy.json" "$S/cl-strategy" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
data['checkout'] = sys.argv[3]
with open(sys.argv[2], 'w') as stream: json.dump(data, stream)
PY
python3 - "$ROOT/bin/wt-profile.py" "$S/cl-strategy" <<'PY' || fail 'strategy file differs from built-in settings'
import importlib.util, sys
spec = importlib.util.spec_from_file_location('wt_profile', sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
actual = module.profile(sys.argv[2]).copy()
actual.pop('checkout')
assert actual == module.FALLBACK
PY
[ "$(python3 "$ROOT/bin/wt-profile.py" / known | head -1)" = "$S/cl-strategy" ] || fail 'cl-strategy was not first derived known repo'
(cd "$S/home" && "$ROOT/bin/wt" serve strategy-feature ri strategy >"$S/out") || fail 'file-backed backend apps failed'
for app in ri strategy; do
  cmp -s "$S/expected-$app.service" "$S/units/cl-strategy-serve-2-$app.service" || fail "$app profile changed unit bytes"
done
(cd "$S/home" && "$ROOT/bin/wt" serve --stop strategy-feature >"$S/out") || fail 'file-backed backend apps stop failed'
(cd "$S/home" && "$ROOT/bin/wt" serve strategy-feature cui-docs >"$S/out") || fail 'file-backed strategy serve failed'
cmp -s "$S/unit-without-profile.service" "$unit" || fail 'cl-strategy file changed unit bytes'
(cd "$S/home" && WT_DRY_RUN=0 "$ROOT/bin/wt" serve strategy-feature cui-docs >"$S/out") || fail 'built-in serve dependency install failed'
[ "$(tail -n 1 "$S/pnpm-cwds")" = "$strategy_tree/apps/ui" ] || fail 'built-in serve installed the wrong workspace'
[ "$(wc -l <"$S/pnpm-cwds")" = 3 ] || fail 'file-backed serve installed extra workspaces'
(cd "$S/home" && "$ROOT/bin/wt" deps strategy-feature >"$S/out") || fail 'built-in deps failed'
[ "$(tail -n 1 "$S/pnpm-cwds")" = "$strategy_tree/apps/ui" ] || fail 'built-in deps did not use apps/ui'
[ "$(wc -l <"$S/pnpm-cwds")" = 4 ] || fail 'built-in deps installed another workspace'

# Older records have no repo field and still identify the built-in repository.
sed -i '/^repo=/d' "$record"
(cd "$S/home" && "$ROOT/bin/wt" status --json >"$S/status.json") || fail 'legacy slot status failed'
python3 - "$S/status.json" <<'PY' || fail 'legacy slot record not loaded'
import json, sys
data = json.load(open(sys.argv[1], encoding='utf-8'))
slot = next(item for item in data['slots'] if item['branch'] == 'strategy-feature')
assert slot['repo'] == 'cl-strategy' and slot['apps'][0]['app'] == 'cui-docs'
assert not slot.get('error'), slot.get('error')
PY
(cd "$S/home" && "$ROOT/bin/wt" serve --stop strategy-feature >"$S/out") || fail 'legacy slot stop failed'
[ ! -e "$record" ] || fail 'legacy slot stop kept record'
[ ! -e "$unit" ] || fail 'legacy slot stop kept unit'

# The legacy CLI alias starts the canonical app.
(cd "$S/home" && "$ROOT/bin/wt" serve strategy-feature ds-demo >"$S/out" 2>"$S/warning") || fail 'legacy app alias was refused'
[ "$(grep -Fc 'ds-demo' "$S/warning")" = 1 ] || fail 'legacy app alias did not emit one notice'
grep -Fq 'cui-docs' "$S/warning" || fail 'legacy app notice omitted the replacement'
grep -Fqx 'apps=cui-docs' "$record" || fail 'legacy app alias did not store the canonical app once'
grep -Fqx 'units=cui-docs' "$record" || fail 'legacy app alias did not store the canonical unit once'
cmp -s "$S/unit-without-profile.service" "$unit" || fail 'legacy app alias changed the canonical unit'
legacy_unit="$S/units/cl-strategy-serve-6-ds-demo.service"
[ ! -e "$legacy_unit" ] || fail 'legacy app alias created a legacy unit'
(cd "$S/home" && "$ROOT/bin/wt" logs strategy-feature ds-demo >"$S/out" 2>"$S/warning") || fail 'legacy logs alias was refused'
grep -Fqx 'cl-strategy-serve-6-cui-docs.service' "$S/out" || fail 'legacy logs alias missed the canonical unit'

# A legacy slot still reads, logs and stops its physical unit.
mv "$unit" "$legacy_unit"
sed -i '/^apps=/s/cui-docs/ds-demo/; /^units=/s/cui-docs/ds-demo/' "$record"
(cd "$S/home" && "$ROOT/bin/wt" status --json >"$S/status.json") || fail 'legacy app status failed'
python3 - "$S/status.json" <<'PY' || fail 'legacy app status did not report CUI docs'
import json, sys
data = json.load(open(sys.argv[1], encoding='utf-8'))
slot = next(item for item in data['slots'] if item['branch'] == 'strategy-feature')
app, = slot['apps']
assert app['app'] == 'cui-docs' and app['label'] == 'CUI docs'
assert app['port'] == 5235 and app['url'] == 'http://strategy-feature.localhost:5235/'
assert not slot.get('error'), slot.get('error')
PY
(cd "$S/home" && "$ROOT/bin/wt" logs strategy-feature cui-docs >"$S/out") || fail 'canonical logs failed for a legacy unit'
grep -Fqx 'cl-strategy-serve-6-ds-demo.service' "$S/out" || fail 'canonical logs missed the legacy unit'
(cd "$S/home" && "$ROOT/bin/wt" serve --stop strategy-feature >"$S/out") || fail 'legacy app dry-run stop failed'
grep -Fq "dry-run    rm -f -- $legacy_unit" "$S/out" || fail 'legacy app dry-run stop did not show unit cleanup'
[ -e "$legacy_unit" ] && [ -e "$record" ] || fail 'legacy app dry-run stop removed the unit or record'
(cd "$S/home" && WT_DRY_RUN=0 "$ROOT/bin/wt" serve --stop strategy-feature >"$S/out") || fail 'legacy app stop failed'
[ ! -e "$record" ] || fail 'legacy app stop kept record'
[ ! -e "$legacy_unit" ] || fail 'legacy app stop kept unit'

# A customised cl-strategy file uses its own command, cwd and deps.
cp "$S/profiles/cl-strategy.json" "$S/strategy-profile.json"
mkdir -p "$strategy_tree/custom"
python3 - "$S/profiles/cl-strategy.json" <<'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path))
data['deps'] = ['custom']
data['apps']['cui-docs']['cwd'] = 'custom'
data['apps']['cui-docs']['command'] = 'echo custom-{offset}-{tenant} --port {port}'
with open(path, 'w') as stream: json.dump(data, stream)
PY
(cd "$S/home" && "$ROOT/bin/wt" deps strategy-feature >"$S/out") || fail 'custom strategy deps failed'
[ "$(tail -n 1 "$S/pnpm-cwds")" = "$strategy_tree/custom" ] || fail 'custom strategy deps were ignored'
(cd "$S/home" && "$ROOT/bin/wt" serve strategy-feature cui-docs >"$S/out") || fail 'custom strategy serve failed'
grep -Fqx "WorkingDirectory=$strategy_tree/custom" "$S/units/cl-strategy-serve-6-cui-docs.service" || fail 'custom strategy cwd was ignored'
grep -Fq 'echo custom-1-mridderikhoff --port 5235' "$S/units/cl-strategy-serve-6-cui-docs.service" || fail 'custom strategy command tokens were ignored'
(cd "$S/home" && "$ROOT/bin/wt" serve --stop strategy-feature >"$S/out") || fail 'custom strategy stop failed'
cp "$S/strategy-profile.json" "$S/profiles/cl-strategy.json"

# A profile command stays shell data; systemd receives an escaped percent path.
cp "$S/profiles/cl-system.json" "$S/docs-profile.json"
mkdir -p "$docs_tree/docs%folder"
python3 - "$S/profiles/cl-system.json" <<'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path, encoding='utf-8'))
data['apps']['system-docs']['cwd'] = 'docs%folder'
data['apps']['system-docs']['command'] = 'echo $HOME/% --port {port}'
with open(path, 'w', encoding='utf-8') as file:
    json.dump(data, file)
PY
(cd "$S/cl-system" && "$ROOT/bin/wt" serve docs-feature >"$S/out") || fail 'profile command serve failed'
unit="$S/units/cl-strategy-serve-6-system-docs.service"
record="$S/state/wt-serve/slot-6"
command_script="$S/state/wt-serve/command-6-system-docs.sh"
grep -Fqx "WorkingDirectory=$docs_tree/docs%%folder" "$unit" || fail 'unit did not escape percent in cwd'
grep -Fqx "ExecStart=/usr/bin/env bash -l $command_script" "$unit" || fail 'unit did not use command script'
grep -Fq 'echo $HOME/% --port 5236' "$command_script" || fail 'command script changed shell variables or percent'
(cd "$S/home" && "$ROOT/bin/wt" serve --stop docs-feature >"$S/out") || fail 'profile command stop failed'

python3 - "$S/profiles/cl-system.json" <<'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path, encoding='utf-8'))
data['apps']['system-docs']['command'] = 'echo first\necho second'
with open(path, 'w', encoding='utf-8') as file:
    json.dump(data, file)
PY
if (cd "$S/cl-system" && "$ROOT/bin/wt" serve docs-feature system-docs >"$S/out" 2>&1); then
  fail 'profile command with newline was accepted'
fi
[ ! -e "$record" ] || fail 'invalid command created a slot record'
[ ! -e "$unit" ] || fail 'invalid command created a unit'
cp "$S/docs-profile.json" "$S/profiles/cl-system.json"

# Same-named branches may have independent slots, but HOME cannot identify one to stop or log.
git -C "$S/cl-strategy" worktree add -q -b docs-feature "$S/cl-strategy/.claude/worktrees/docs-feature" develop
strategy_docs_tree="$S/cl-strategy/.claude/worktrees/docs-feature"
(cd "$S/cl-system" && "$ROOT/bin/wt" serve docs-feature system-docs >"$S/out") || fail 'duplicate profile serve failed'
(cd "$S/cl-strategy" && "$ROOT/bin/wt" serve docs-feature cui-docs >"$S/out") || fail 'duplicate built-in serve failed'
[ -f "$S/state/wt-serve/slot-6" ] && [ -f "$S/state/wt-serve/slot-7" ] || fail 'duplicate branches did not get separate slots'
printf '{invalid json\n' >"$S/profiles/invalid.json"
(cd "$S/home" && "$ROOT/bin/wt" status --json >"$S/status.json" 2>"$S/warning") || fail 'status with invalid profile failed'
[ "$(grep -Fc 'wt: warning:' "$S/warning")" = 1 ] || fail 'status repeated invalid profile warning'
grep -Fq 'invalid.json' "$S/warning" || fail 'status warning omitted invalid profile file'
python3 - "$S/status.json" <<'PY' || fail 'status lost a slot with invalid profile'
import json, sys
assert len(json.load(open(sys.argv[1]))['slots']) >= 2
PY
rm "$S/profiles/invalid.json"
if (cd "$S/home" && "$ROOT/bin/wt" serve --stop docs-feature >"$S/out" 2>&1); then
  fail 'ambiguous stop succeeded'
fi
grep -Fq "$docs_tree" "$S/out" || fail 'ambiguous stop omitted profile path'
grep -Fq "$strategy_docs_tree" "$S/out" || fail 'ambiguous stop omitted built-in path'
[ -f "$S/state/wt-serve/slot-6" ] && [ -f "$S/state/wt-serve/slot-7" ] || fail 'ambiguous stop changed slots'
if (cd "$S/home" && "$ROOT/bin/wt" logs docs-feature >"$S/out" 2>&1); then
  fail 'ambiguous logs succeeded'
fi
grep -Fq "$docs_tree" "$S/out" || fail 'ambiguous logs omitted profile path'
grep -Fq "$strategy_docs_tree" "$S/out" || fail 'ambiguous logs omitted built-in path'
(cd "$S/cl-system" && "$ROOT/bin/wt" serve --stop docs-feature >"$S/out") || fail 'contextual profile stop failed'
(cd "$S/cl-strategy" && "$ROOT/bin/wt" serve --stop docs-feature >"$S/out") || fail 'contextual built-in stop failed'
echo 'wt-profiles: all cases passed'
