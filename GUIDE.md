# Step by step: certificate login for your sandboxes (Mac, cloud, Windows)

`acme` and `1234567` are placeholders: use your own short company name and NetSuite account ID. The scripts' commands and options are in the [README](README.md).

The examples use four sandboxes, SB1 to SB4. Use as many as you have. Before you start, check the NetSuite requirements in the [README](README.md#before-you-start). You need [Homebrew](https://brew.sh) on a Mac.

Steps marked **manual** are done in NetSuite, a password manager or a settings page. Everything else is Terminal or PowerShell. These steps have not yet been run on a real Mac, Windows PC or NetSuite account.

## Part A: once per computer

### A1. Mac
```bash
brew install node@24 openjdk@21 openssl@3
grep -q 'brew --prefix node@24' ~/.zshrc 2>/dev/null || echo 'export PATH="$(brew --prefix node@24)/bin:$(brew --prefix openjdk@21)/bin:$(brew --prefix openssl@3)/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
git clone https://github.com/deancabansag/netsuite-suitecloud-m2m-auth ~/netsuite-suitecloud-m2m-auth
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh check
```
Installing the CLI accepts the [Oracle Free Use Terms](https://www.oracle.com/downloads/licenses/oracle-free-license.html). Oracle lists Oracle JDK as the supported Java; these steps use OpenJDK builds.

### A2. Windows (PowerShell)
Git for Windows includes `openssl`.
```powershell
winget install Git.Git
winget install OpenJS.NodeJS.24
winget install EclipseAdoptium.Temurin.21.JDK
```
Close and reopen PowerShell. If Windows later says running scripts is disabled when you type `npm` or `suitecloud`, run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once.
```powershell
npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
git clone https://github.com/deancabansag/netsuite-suitecloud-m2m-auth $HOME\netsuite-suitecloud-m2m-auth
powershell -ExecutionPolicy Bypass -File $HOME\netsuite-suitecloud-m2m-auth\netsuite-suitecloud-m2m-auth.ps1 check
```

## Part B: once per company

### B1. Mac: make the key and a project
```bash
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh keygen --name acme
mkdir -p ~/netsuite-projects && cd ~/netsuite-projects
suitecloud project:create --type ACCOUNTCUSTOMIZATION --projectname acme-auth
```
The key and certificate are in `~/.netsuite-suitecloud-m2m-auth/acme/`. **Manual:** save `private.pem` in your password manager.

### B2. NetSuite, in each of SB1 to SB4 (manual)
1. Setup > Integration > OAuth 2.0 Client Credentials (M2M) Setup > Create New.
2. Pick your user, your role, and the application "SuiteCloud Development Integration".
3. Upload `~/.netsuite-suitecloud-m2m-auth/acme/public.pem` and copy the Certificate ID.

## Part C: Mac logins

Run once per sandbox, changing `N` and `CERT`:
```bash
N=1
CERT=paste_certificate_id_here
cd ~/netsuite-projects/acme-auth
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh setup --name acme --authid acme-sb$N --account 1234567_SB$N --certificateid $CERT
```
The first run creates a passkey and keeps it in the Keychain.

Day to day, from the project folder:
```bash
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh run account:manageauth --list
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh run account:setup:ci --select acme-sb2
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh run project:validate --server
```

## Part D: cloud environment (Linux)

In the environment's settings (**manual**):
- Allow network access to `*.netsuite.com`.
- Make sure Node.js 24 and JDK 17 or 21 are installed.
- Add `SUITECLOUD_CI` with the value `1`.
- Add the two secrets below. On the Mac, run one line, paste it into the settings, then run the next.

`SUITECLOUD_CI_PASSKEY`:
```bash
security find-generic-password -s netsuite-suitecloud-m2m-auth -w | tr -d '\n' | pbcopy
```
`SUITECLOUD_CI_P12_B64`:
```bash
base64 -i ~/.suitecloud-sdk/credentials_ci.p12 | tr -d '\n' | pbcopy
```
Add this to the environment's setup script. Setting `SUITECLOUD_CLI_ACCEPT_LICENSE=true` accepts the [Oracle Free Use Terms](https://www.oracle.com/downloads/licenses/oracle-free-license.html).
```bash
SUITECLOUD_CLI_ACCEPT_LICENSE=true npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
if [ -n "${SUITECLOUD_CI_P12_B64:-}" ]; then
  (umask 077; mkdir -p ~/.suitecloud-sdk; printf %s "$SUITECLOUD_CI_P12_B64" | base64 -d > ~/.suitecloud-sdk/credentials_ci.p12)
fi
```
If your environment doesn't expose its variables to the setup script, run the `if` block at the start of each session instead.

Then, inside an SDF project in the cloud, pick a login and check it:
```bash
suitecloud account:setup:ci --select acme-sb1
suitecloud account:manageauth --list
```
The login file holds your private key, so anyone who can read the environment can act in NetSuite with that role.

### More than one company

The CLI keeps every login in one file, `credentials_ci.p12`, so copying it somewhere sends all of them. Keep one copy per company, each with its own passkey.

Before the first `setup` for a second company (here `globex`), set the first company's file aside:
```bash
mv -n ~/.suitecloud-sdk/credentials_ci.p12 ~/.suitecloud-sdk/credentials_ci.acme.p12
export SUITECLOUD_CI_PASSKEY="$(openssl rand -hex 32)"   # save it in your password manager
```
To switch companies, first save the file in use under **its own** company name, then copy the other one in. Going from `globex` back to `acme`:
```bash
cp ~/.suitecloud-sdk/credentials_ci.p12 ~/.suitecloud-sdk/credentials_ci.globex.p12
cp ~/.suitecloud-sdk/credentials_ci.acme.p12 ~/.suitecloud-sdk/credentials_ci.p12
unset SUITECLOUD_CI_PASSKEY   # acme uses the passkey in the Keychain
```
Going to `globex` again, swap the two names and set `SUITECLOUD_CI_PASSKEY` to its saved passkey.

## Part E: Windows

**Manual:** copy `private.pem` to `%USERPROFILE%\.netsuite-suitecloud-m2m-auth\acme\` through your password manager or an RDP drive. Not by email, chat or git. Create the folder first with `mkdir $HOME\.netsuite-suitecloud-m2m-auth\acme`.

```powershell
$tool = "$HOME\netsuite-suitecloud-m2m-auth\netsuite-suitecloud-m2m-auth.ps1"
mkdir $HOME\netsuite-projects -Force; cd $HOME\netsuite-projects
suitecloud project:create --type ACCOUNTCUSTOMIZATION --projectname acme-auth
cd acme-auth
$N = 1
$CERT = "paste_certificate_id_here"
powershell -ExecutionPolicy Bypass -File $tool setup --name acme --authid "acme-sb$N" --account "1234567_SB$N" --certificateid $CERT
```
Repeat the last three lines for each sandbox. Then delete the copied `private.pem`.

## Production (only if needed)

A production login can change live data. Use a separate key, keep it on the Mac, and keep its login file apart from the sandbox one (see [More than one company](#more-than-one-company), treating `acmeprod` as another company).
```bash
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh keygen --name acmeprod
cd ~/netsuite-projects/acme-auth
~/netsuite-suitecloud-m2m-auth/netsuite-suitecloud-m2m-auth.sh setup --name acmeprod --authid acme-prod --account 1234567 --certificateid paste_certificate_id_here
```

## Later
- Certificates last two years at most. See "Rotating a certificate" in the README.
- A sandbox refresh clears the mapping: repeat B2, Part C and Part D for that sandbox.
