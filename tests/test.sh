#!/usr/bin/env bash
# Runs the macOS script against stand-in suitecloud and security commands.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/project"; touch "$tmp/project/suitecloud.config.js"
cat > "$tmp/bin/suitecloud" <<'STUB'
#!/usr/bin/env bash
echo "CI=${SUITECLOUD_CI:-} KEYLEN=${#SUITECLOUD_CI_PASSKEY} FALLBACK=${SUITECLOUD_FALLBACK_PASSKEY:-none} ARGS=$*"
exit "${STUB_EXIT:-0}"
STUB
cat > "$tmp/bin/security" <<'STUB'
#!/usr/bin/env bash
if [ "$1" = -i ]; then read -r line; line="${line##*-w \"}"; printf '%s' "${line%\"}" > "$STORE"; exit 0; fi
[ -f "$STORE" ] && cat "$STORE" || exit 44
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH" STORE="$tmp/store" NETSUITE_SUITECLOUD_M2M_AUTH_HOME="$tmp/home dir"
unset SUITECLOUD_CI_PASSKEY SUITECLOUD_CI || true
export SUITECLOUD_FALLBACK_PASSKEY=leftover
s="$root/netsuite-suitecloud-m2m-auth.sh"
fail() { echo "FAIL: $*"; exit 1; }
has() { case "$1" in *"$2"*) ;; *) fail "expected '$2' in: $1" ;; esac; }

if "$s" run project:deploy >/dev/null 2>&1; then fail "run without a passkey should fail"; fi
"$s" keygen --name sb1 >/dev/null 2>&1
openssl x509 -in "$tmp/home dir/sb1/public.pem" -noout -text | grep -q '4096 bit' || fail "key size"
if "$s" keygen --name sb1 >/dev/null 2>&1; then fail "keygen must not overwrite"; fi
if "$s" keygen --name x --days 731 >/dev/null 2>&1; then fail "days limit"; fi
if "$s" keygen --name ../x >/dev/null 2>&1; then fail "bad name"; fi
out="$("$s" setup --name sb1 --authid a1 --account 123_SB1 --certificateid cid --project "$tmp/project")"
has "$out" "CI=1 KEYLEN=64 FALLBACK=none ARGS=account:setup:ci --authid a1 --account 123_SB1 --certificateid cid --privatekeypath"
first="$(cat "$STORE")"
out="$("$s" run project:validate --server)"
has "$out" "ARGS=project:validate --server"
[ "$(cat "$STORE")" = "$first" ] || fail "passkey changed"
rc=0; STUB_EXIT=7 "$s" run project:deploy >/dev/null || rc=$?
[ "$rc" = 7 ] || fail "exit code not passed through ($rc)"
if "$s" setup --authid a1 --account 1 --certificateid c --name sb1 --project "$tmp" >/dev/null 2>&1; then fail "non-project accepted"; fi
if SUITECLOUD_CI_PASSKEY=short "$s" run x >/dev/null 2>&1; then fail "short passkey accepted"; fi
echo "All shell tests passed."
