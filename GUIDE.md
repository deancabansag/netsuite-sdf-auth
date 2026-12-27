# How to: certificate login with the helper scripts (Mac, cloud, Windows)

This walks through every step from an empty computer to running SuiteCloud commands against your sandboxes. The full list of commands and options is in the [README](README.md).

These steps have automated tests against a stand-in CLI, but have not yet been verified against a real NetSuite account. Start with one sandbox.

## Contents

1. [How it works](#how-it-works)
2. [Before you start](#before-you-start)
3. [Step 1: install the tools and the scripts](#step-1-install-the-tools-and-the-scripts)
4. [Step 2: make your key](#step-2-make-your-key)
5. [Step 3: upload the certificate in NetSuite](#step-3-upload-the-certificate-in-netsuite)
6. [Step 4: create a project and register each sandbox](#step-4-create-a-project-and-register-each-sandbox)
7. [Step 5: check it and use it](#step-5-check-it-and-use-it)
8. [Step 6: cloud environment](#step-6-cloud-environment)
9. [Step 7: Windows](#step-7-windows)
10. [More than one company](#more-than-one-company)
11. [Production](#production)
12. [Renewing, refreshing and removing](#renewing-refreshing-and-removing)
13. [Troubleshooting](#troubleshooting)

## How it works

| Piece | What it is | Who sees it |
|---|---|---|
| `private.pem` | Your private key | Only you |
| `public.pem` | The certificate | You upload it to NetSuite |
| Certificate ID | NetSuite's name for the uploaded certificate | Not a secret |
| Passkey | Encrypts the CLI's login file | Only you. The script makes and stores it |
| `credentials_ci.p12` | The CLI's login file, holding every auth ID and your key | Only you |
| Auth ID | Your name for one login, such as `acme-sb1` | Not a secret |

One key can be uploaded to every sandbox of a company. Each sandbox gets its own Certificate ID and auth ID.

## Before you start

- A NetSuite account with OAuth 2.0 enabled.
- A role with the SuiteCloud Development Framework permission and "Log in using OAuth 2.0 Access Tokens". To create the certificate mapping you also need to be an administrator or have *OAuth 2.0 Authorized Applications Management*.
- Your account ID, from Setup > Company > Company Information. A sandbox looks like `1234567_SB1`.
- A password manager.
- On a Mac, [Homebrew](https://brew.sh).

The examples use the company name `acme`, account `1234567` and sandboxes SB1 to SB4. Replace them with yours. Steps marked **manual** happen in NetSuite, a password manager or a settings page.

## Step 1: install the tools and the scripts

Once per computer.

### Mac (Terminal)

Install Node.js, Java and OpenSSL:
```bash
brew install node@24 openjdk@21 openssl@3
```
Put them on your PATH (adds one line to `~/.zshrc`):
```bash
echo 'export PATH="$(brew --prefix node@24)/bin:$(brew --prefix openjdk@21)/bin:$(brew --prefix openssl@3)/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```
Install the SuiteCloud CLI. This accepts the [Oracle Free Use Terms](https://www.oracle.com/downloads/licenses/oracle-free-license.html):
```bash
npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
```
Download the scripts and check the tools:
```bash
git clone https://github.com/deancabansag/netsuite-suitecloud-m2m-auth ~/netsuite-suitecloud-m2m-auth
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh check
```
**You should see** `found` beside `node`, `java`, `openssl`, `suitecloud` and `security`, then the Node and Java versions. Node should start with `v24`, and Java should be 17 or 21. Anything marked `MISSING` has to be installed before you go on.

Oracle lists Oracle JDK as the supported Java; these steps use OpenJDK builds.

To get script updates later: `git -C ~/netsuite-suitecloud-m2m-auth pull`.

### Windows (PowerShell)

```powershell
winget install Git.Git
winget install OpenJS.NodeJS.24
winget install EclipseAdoptium.Temurin.21.JDK
```
Close and reopen PowerShell. If it says running scripts is disabled when you type `npm` or `suitecloud`, run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once.
```powershell
npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
git clone https://github.com/deancabansag/netsuite-suitecloud-m2m-auth $HOME\netsuite-suitecloud-m2m-auth
powershell -ExecutionPolicy Bypass -File $HOME\netsuite-suitecloud-m2m-auth\netsuite-suitecloud-m2m-auth.ps1 check
```
**You should see** `found` beside `node`, `java`, `suitecloud` and `openssl`.

## Step 2: make your key

Once per company, on your main computer (the Mac in these examples).

```bash
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh keygen --name acme
```
**What it does:** creates a 4096-bit key and a certificate valid for two years (change with `--days`), readable only by you.

**You should see** the two file paths and the NetSuite upload instructions:
- `~/.netsuite-suitecloud-m2m-auth/acme/private.pem`: keep it secret.
- `~/.netsuite-suitecloud-m2m-auth/acme/public.pem`: the one you upload.

**Manual:** save a copy of `private.pem` in your password manager.

It never overwrites an existing key. To make a new one, use a new `--name`.

**Already have a key?** Skip `keygen` and add `--privatekeypath /path/to/private.pem` to every `setup` command below. Upload the certificate that matches that key.

## Step 3: upload the certificate in NetSuite

**Manual.** Do this in each sandbox.

To find the file on a Mac: `open ~/.netsuite-suitecloud-m2m-auth/acme`.

1. Log in to the sandbox.
2. Go to Setup > Integration > Manage Authentication > OAuth 2.0 Client Credentials (M2M) Setup.
3. Choose **Create New**.
4. Pick your user, your role, and the application **SuiteCloud Development Integration**.
5. Upload `public.pem` and save.
6. Copy the **Certificate ID** and note which sandbox it belongs to.

## Step 4: create a project and register each sandbox

The CLI only registers a login from inside an SDF project.

Create one (skip if you already have a project, and use its folder below):
```bash
mkdir -p ~/netsuite-projects && cd ~/netsuite-projects
suitecloud project:create --type ACCOUNTCUSTOMIZATION --projectname acme-auth
```
Then run this once per sandbox, changing `N` and `CERT`:
```bash
N=1
CERT=paste_certificate_id_here
cd ~/netsuite-projects/acme-auth
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh setup --name acme --authid acme-sb$N --account 1234567_SB$N --certificateid $CERT
```
**What it does:** registers the auth ID `acme-sbN` using your key, and makes it this project's default.

**The first time** you also see `Created a new passkey and saved it in the Keychain`. You never have to type it. If macOS asks to allow access to the Keychain, allow it.

## Step 5: check it and use it

Use `run` in front of every SuiteCloud command. It supplies the passkey and machine-to-machine mode, so a plain `suitecloud ...` command in a new terminal won't work.

From a project folder:

| To | Command after `netsuite-suitecloud-m2m-auth.sh` |
|---|---|
| List your logins | `run account:manageauth --list` |
| Show one login | `run account:manageauth --info acme-sb1` |
| Switch this project to SB2 | `run account:setup:ci --select acme-sb2` |
| Check the project against the account | `run project:validate --server` |
| Preview a deployment | `run project:deploy --dryrun` |
| Deploy (changes the account) | `run project:deploy` |

For example:
```bash
cd ~/netsuite-projects/acme-auth
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh run account:manageauth --list
```
**You should see** one line for each sandbox you registered.

To shorten the command, add an alias to `~/.zshrc`:
```bash
echo 'alias nsm2m="$HOME/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh"' >> ~/.zshrc
source ~/.zshrc
nsm2m run account:manageauth --list
```

## Step 6: cloud environment

For a Linux cloud environment that should use the logins you made on the Mac. The login file holds your private key, so anyone who can read the environment can act in NetSuite with your role.

In the environment's settings (**manual**):
- Allow network access to `*.netsuite.com`.
- Make sure Node.js 24 and JDK 17 or 21 are installed.
- Add `SUITECLOUD_CI` with the value `1`.

Add two secrets. On the Mac, run one command, paste into the settings, then run the next.

`SUITECLOUD_CI_PASSKEY`:
```bash
security find-generic-password -s netsuite-suitecloud-m2m-auth -w | tr -d '\n' | pbcopy
```
`SUITECLOUD_CI_P12_B64`:
```bash
base64 -i ~/.suitecloud-sdk/credentials_ci.p12 | tr -d '\n' | pbcopy
```
Then clear the clipboard: `pbcopy < /dev/null`.

Add this to the environment's setup script. Setting `SUITECLOUD_CLI_ACCEPT_LICENSE=true` accepts the [Oracle Free Use Terms](https://www.oracle.com/downloads/licenses/oracle-free-license.html).
```bash
SUITECLOUD_CLI_ACCEPT_LICENSE=true npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
if [ -n "${SUITECLOUD_CI_P12_B64:-}" ]; then
  (umask 077; mkdir -p ~/.suitecloud-sdk; printf %s "$SUITECLOUD_CI_P12_B64" | base64 -d > ~/.suitecloud-sdk/credentials_ci.p12)
fi
```
If your environment doesn't give the setup script those variables, run the `if` block at the start of each session.

Start a new session, open an SDF project, and check:
```bash
suitecloud account:setup:ci --select acme-sb1
suitecloud account:manageauth --list
```
Plain `suitecloud` works here because the two variables are set for every command.

## Step 7: Windows

Do Step 1 for Windows first. Then copy your key over.

**Manual:** create the folder, then copy `private.pem` into it through your password manager or an RDP drive. Never by email, chat or git.
```powershell
mkdir $HOME\.netsuite-suitecloud-m2m-auth\acme
```
Create a project:
```powershell
mkdir $HOME\netsuite-projects -Force; cd $HOME\netsuite-projects
suitecloud project:create --type ACCOUNTCUSTOMIZATION --projectname acme-auth
cd acme-auth
```
Register each sandbox, changing `$N` and `$CERT`. The Certificate IDs are the same ones from Step 3.
```powershell
$tool = "$HOME\netsuite-suitecloud-m2m-auth\netsuite-suitecloud-m2m-auth.ps1"
$N = 1
$CERT = "paste_certificate_id_here"
powershell -ExecutionPolicy Bypass -File $tool setup --name acme --authid "acme-sb$N" --account "1234567_SB$N" --certificateid $CERT
```
Check it:
```powershell
powershell -ExecutionPolicy Bypass -File $tool run account:manageauth --list
```
Windows makes its own passkey and keeps it encrypted for your Windows user. Once every sandbox is listed, delete the copied `private.pem`.

## More than one company

The CLI keeps every login in one file, `credentials_ci.p12`, so copying that file somewhere sends all of them. Keep one copy per company, each with its own passkey.

Before the first `setup` for a second company (here `globex`), set the first company's file aside and make a passkey for the second:
```bash
mv -n ~/.suitecloud-sdk/credentials_ci.p12 ~/.suitecloud-sdk/credentials_ci.acme.p12
export SUITECLOUD_CI_PASSKEY="$(openssl rand -hex 32)"
printf %s "$SUITECLOUD_CI_PASSKEY" | pbcopy   # save it in your password manager
```
Then do Steps 2 to 5 with `globex`.

To switch, first save the file in use under **its own** company name, then copy the other one in.

From `globex` back to `acme`:
```bash
cp ~/.suitecloud-sdk/credentials_ci.p12 ~/.suitecloud-sdk/credentials_ci.globex.p12
cp ~/.suitecloud-sdk/credentials_ci.acme.p12 ~/.suitecloud-sdk/credentials_ci.p12
unset SUITECLOUD_CI_PASSKEY   # acme uses the passkey in the Keychain
```
From `acme` to `globex`:
```bash
cp ~/.suitecloud-sdk/credentials_ci.p12 ~/.suitecloud-sdk/credentials_ci.acme.p12
cp ~/.suitecloud-sdk/credentials_ci.globex.p12 ~/.suitecloud-sdk/credentials_ci.p12
read -rs "SUITECLOUD_CI_PASSKEY?globex passkey: "; export SUITECLOUD_CI_PASSKEY; echo
```
The `read` line is for zsh, the Mac's default shell.

## Production

Only if you need it. A production login can change live data. Use a separate key, keep it on one computer, and keep its login file apart from the sandbox one by treating `acmeprod` as another company under [More than one company](#more-than-one-company).

```bash
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh keygen --name acmeprod
```
Upload its `public.pem` in production (Step 3), choosing the role with the fewest permissions that does the job. Then:
```bash
cd ~/netsuite-projects/acme-auth
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh setup --name acmeprod --authid acme-prod --account 1234567 --certificateid paste_certificate_id_here
```
Run `run project:deploy --dryrun` before any deployment, and switch the project back to a sandbox afterwards.

## Renewing, refreshing and removing

- **Certificate about to expire** (two years at most): run `keygen --name acme-2`, upload the new `public.pem`, run `setup --name acme-2` for each sandbox, then revoke the old certificate in NetSuite.
- **Sandbox refreshed:** the mapping is cleared. Repeat Step 3 and Step 4 for that sandbox, then Step 6 if you use the cloud.
- **Remove one login:** `run account:manageauth --remove acme-sb1`, then revoke its certificate in NetSuite.
- **Key may have leaked:** revoke the certificate in NetSuite first, then make a new key.

## Troubleshooting

| Message | Cause | Fix |
|---|---|---|
| `MISSING` in `check` | A tool isn't installed or isn't on PATH | Redo Step 1 and open a new terminal |
| `... is not an SDF project` | `setup` ran outside a project | `cd` into the project, or add `--project DIR` |
| `No manifest.xml file was found` | A SuiteCloud command ran outside a project | `cd` into the project |
| `Private key not found` | Wrong `--name`, or no key yet | Check the folder under `~/.netsuite-suitecloud-m2m-auth`, or run `keygen` |
| `private.pem already exists` | A key with that name exists | Keep using it, or choose a new `--name` |
| `No passkey found` | `run` before any `setup` on this computer | Run `setup`, or set `SUITECLOUD_CI_PASSKEY` |
| `Machine-to-machine authentication is not allowed` | `account:setup:ci` ran without a passkey | Put `run` in front of the command |
| `Secure storage is inaccessible` | No passkey, or the wrong one for this login file | Use `run`. If the file was made with another passkey, set `SUITECLOUD_CI_PASSKEY` to that one, or set the file aside and run `setup` again |
| `There are no authentication IDs available` | Nothing registered in this login file | Run `setup`, or copy the right company's file in |
| NetSuite rejects the login | Certificate revoked, expired or cleared by a refresh, wrong Certificate ID or account ID, or a missing role permission | Redo Step 3 and check [Before you start](#before-you-start) |
| Running scripts is disabled (Windows) | PowerShell execution policy | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| Blocked or unknown host (cloud) | Network not allowed | Allow `*.netsuite.com` |

When you ask for help, send the command and the error message. Never send `private.pem`, a `.p12` file or a passkey.
