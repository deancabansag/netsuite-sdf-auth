# Instructions for AI agents

This repo sets up and uses certificate (machine-to-machine) login for the NetSuite SuiteCloud CLI. Follow [GUIDE.md](GUIDE.md) for the steps and [README.md](README.md) for every command and option. Don't invent commands or flags.

## Before you start

1. Work out where you are running: macOS, Windows or a Linux cloud environment.
2. Run `check` to see which tools are missing.
3. Ask the person for: a short company name, the NetSuite account ID, which environments (SB1 to SB4, or production), and the name of each login.

| Where | Script |
|---|---|
| macOS, Linux | `./netsuite-suitecloud-m2m-auth.sh <command>` |
| Windows | `powershell -ExecutionPolicy Bypass -File .\netsuite-suitecloud-m2m-auth.ps1 <command>` |

The commands are `check`, `keygen`, `setup` and `run`. Use `run` for every SuiteCloud command, for example `run account:manageauth --list`. On Linux there is no Keychain, so `SUITECLOUD_CI_PASSKEY` must already be set.

`setup` needs an SDF project folder: run it from one, or pass `--project DIR`.

## Steps only the person can do

Stop, give the exact instructions, and wait for them to confirm:

- Uploading `public.pem` in NetSuite (GUIDE.md Step 3). They give you back the Certificate ID, which is not a secret.
- Saving the key or passkey in a password manager.
- Setting environment variables in a cloud environment's settings.
- Accepting Oracle's license. Installing the CLI accepts it, so ask before you install or set `SUITECLOUD_CLI_ACCEPT_LICENSE`.
- Copying `private.pem` to another computer.

## Secrets

- Never print, read out, log, commit or upload `private.pem`, `passkey.dpapi`, a `.p12` file or a passkey.
- Never ask the person to paste any of them into the chat.
- When a secret has to move, copy it to the clipboard with a command from GUIDE.md and let the person paste it.

## Safety

- Ask before `keygen` for an existing login name, before replacing or moving a login file, and before deleting anything.
- Every `setup` writes to the one file `~/.suitecloud-sdk/credentials_ci.p12`. Before adding a second company or production, read "More than one company" in GUIDE.md.
- Treat an account ID without `_SB` as production. Before any command that changes an account (`project:deploy`, `file:upload`), say which account it targets and wait for a clear yes. For production, ask every time.
- If a command fails, report the error as it is. Don't switch to browser login or weaken permissions to get past it.

## Changing the scripts

Keep the `.sh` compatible with bash 3.2 and the `.ps1` with Windows PowerShell 5.1. Make the same change in both, then run `tests/test.sh` and `tests/test.ps1`.
