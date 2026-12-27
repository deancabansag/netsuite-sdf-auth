#!/usr/bin/env bash
# NetSuite SuiteCloud M2M Authorization Helper (OAuth 2.0 client credentials) for macOS.
# Keep this compatible with bash 3.2, the version macOS ships.
set -euo pipefail

HOME_DIR="${NETSUITE_SUITECLOUD_M2M_AUTH_HOME:-$HOME/.netsuite-suitecloud-m2m-auth}"
SERVICE="netsuite-suitecloud-m2m-auth"

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'USAGE'
Usage: netsuite-suitecloud-m2m-auth.sh <command> [options]

  check                        Show whether the required tools are installed
  keygen  [--name N] [--days D]
                               Create a private key and the certificate to upload
  setup   --authid ID --account ACCT --certificateid CID
          [--privatekeypath PATH] [--name N] [--project DIR] [--domain D]
                               Register an auth ID with SuiteCloud CLI
  run     <suitecloud args>    Run any suitecloud command in machine-to-machine mode

The passkey is taken from SUITECLOUD_CI_PASSKEY if set. Otherwise one is
generated once and kept in the macOS Keychain.
USAGE
}

need() { command -v "$1" >/dev/null 2>&1 || die "$1 is not installed or not on PATH."; }

valid_name() {
  case "$1" in
    ''|*[!A-Za-z0-9_-]*) die "--name may only contain letters, digits, - and _." ;;
  esac
}

stored_passkey() {
  security find-generic-password -a "$(id -un)" -s "$SERVICE" -w 2>/dev/null
}

# Sets PASSKEY. $1 = "create" generates and stores one when none exists.
load_passkey() {
  if [ -n "${SUITECLOUD_CI_PASSKEY:-}" ]; then
    PASSKEY="$SUITECLOUD_CI_PASSKEY"
  else
    need security
    if ! PASSKEY="$(stored_passkey)"; then
      [ "${1:-}" = create ] || die "No passkey found. Run 'setup' first, or set SUITECLOUD_CI_PASSKEY."
      need openssl
      PASSKEY="$(openssl rand -hex 32)"
      # Fed on stdin so the passkey never appears in the process list.
      printf 'add-generic-password -a "%s" -s "%s" -w "%s"\n' "$(id -un)" "$SERVICE" "$PASSKEY" | security -i >/dev/null
      [ "$(stored_passkey)" = "$PASSKEY" ] || die "Could not save the passkey to the Keychain."
      echo "Created a new passkey and saved it in the Keychain (service: $SERVICE)."
    fi
  fi
  case "$PASSKEY" in *[!A-Za-z0-9]*) die "The passkey must be letters and digits only." ;; esac
  if [ "${#PASSKEY}" -lt 32 ] || [ "${#PASSKEY}" -gt 100 ]; then
    die "The passkey must be 32 to 100 characters."
  fi
}

suitecloud_ci() {
  env -u SUITECLOUD_FALLBACK_PASSKEY SUITECLOUD_CI=1 SUITECLOUD_CI_PASSKEY="$PASSKEY" suitecloud "$@"
}

cmd_check() {
  local ok=0 tool
  for tool in node java openssl suitecloud security; do
    if command -v "$tool" >/dev/null 2>&1; then echo "found    $tool"
    else echo "MISSING  $tool"; ok=1; fi
  done
  if command -v node >/dev/null 2>&1; then
    echo "node $(node --version)  (SuiteCloud CLI asks for Node.js 24 LTS)"
  fi
  if command -v java >/dev/null 2>&1; then
    echo "$(java -version 2>&1 | grep -m1 version || true)  (SuiteCloud CLI asks for JDK 17 or 21)"
  fi
  return $ok
}

cmd_keygen() {
  local name=default days=730
  while [ $# -gt 0 ]; do
    case "$1" in
      --name) [ $# -ge 2 ] || die "--name needs a value."; name="$2"; shift 2 ;;
      --days) [ $# -ge 2 ] || die "--days needs a value."; days="$2"; shift 2 ;;
      *) die "Unknown option for keygen: $1" ;;
    esac
  done
  valid_name "$name"
  case "$days" in ''|*[!0-9]*) die "--days must be a number." ;; esac
  if [ "$days" -lt 1 ] || [ "$days" -gt 730 ]; then die "--days must be 1 to 730 (NetSuite's maximum is two years)."; fi
  need openssl
  local dir="$HOME_DIR/$name"
  [ ! -e "$dir/private.pem" ] || die "$dir/private.pem already exists. Use another --name to rotate."
  (umask 077; mkdir -p "$dir")
  (umask 077; openssl req -new -x509 -newkey rsa:4096 -nodes -sha256 \
    -sigopt rsa_padding_mode:pss -sigopt rsa_pss_saltlen:64 \
    -days "$days" -subj "/CN=netsuite-m2m-$name" \
    -keyout "$dir/private.pem" -out "$dir/public.pem")
  chmod 600 "$dir/private.pem"
  cat <<DONE

Private key:  $dir/private.pem   (keep it secret)
Certificate:  $dir/public.pem    (upload this one)

In NetSuite: Setup > Integration > Manage Authentication >
OAuth 2.0 Client Credentials (M2M) Setup > Create New.
Pick the entity and role, choose the application
"SuiteCloud Development Integration", upload public.pem, and copy the Certificate ID.
DONE
}

cmd_setup() {
  local authid='' account='' certid='' key='' name=default project="$PWD" domain=''
  while [ $# -gt 0 ]; do
    case "$1" in
      --authid|--account|--certificateid|--privatekeypath|--name|--project|--domain)
        [ $# -ge 2 ] || die "$1 needs a value."
        case "$1" in
          --authid) authid="$2" ;;
          --account) account="$2" ;;
          --certificateid) certid="$2" ;;
          --privatekeypath) key="$2" ;;
          --name) name="$2" ;;
          --project) project="$2" ;;
          --domain) domain="$2" ;;
        esac
        shift 2 ;;
      *) die "Unknown option for setup: $1" ;;
    esac
  done
  [ -n "$authid" ] || die "--authid is required."
  [ -n "$account" ] || die "--account is required."
  [ -n "$certid" ] || die "--certificateid is required."
  valid_name "$name"
  [ -n "$key" ] || key="$HOME_DIR/$name/private.pem"
  [ -f "$key" ] || die "Private key not found: $key (run 'keygen' first)."
  key="$(cd "$(dirname "$key")" && pwd)/$(basename "$key")"
  [ -d "$project" ] || die "Project folder not found: $project"
  if [ ! -f "$project/suitecloud.config.js" ] && [ ! -f "$project/manifest.xml" ]; then
    die "$project is not an SDF project. Run this from one, or pass --project."
  fi
  need suitecloud
  load_passkey create
  local args
  args=(account:setup:ci --authid "$authid" --account "$account" --certificateid "$certid" --privatekeypath "$key")
  [ -z "$domain" ] || args+=(--domain "$domain")
  (cd "$project" && suitecloud_ci "${args[@]}")
}

cmd_run() {
  [ $# -gt 0 ] || die "Give a suitecloud command, for example: run project:validate --server"
  need suitecloud
  load_passkey
  suitecloud_ci "$@"
}

command="${1:-help}"
[ $# -eq 0 ] || shift
case "$command" in
  check)  cmd_check ;;
  keygen) cmd_keygen "$@" ;;
  setup)  cmd_setup "$@" ;;
  run)    cmd_run "$@" ;;
  help|-h|--help) usage ;;
  *) usage >&2; die "Unknown command: $command" ;;
esac
