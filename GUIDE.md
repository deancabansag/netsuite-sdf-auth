# Step by step: certificate login for SB1 to SB4 (Mac, cloud, Windows VM)

`acme` and `1234567` are placeholders: use your own short company name and NetSuite account ID. The scripts' commands and options are in the [README](README.md).

Steps marked **manual** are done in NetSuite, a password manager or a settings page. Everything else is Terminal or PowerShell. These steps have not yet been run on a real Mac, Windows PC or NetSuite account.

## Part A: once per computer

### A1. Mac
```bash
brew install node@24 openjdk@21 openssl@3
grep -q 'brew --prefix node@24' ~/.zshrc 2>/dev/null || echo 'export PATH="$(brew --prefix node@24)/bin:$(brew --prefix openjdk@21)/bin:$(brew --prefix openssl@3)/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
git clone https://github.com/deancabansag/netsuite-sdf-auth ~/netsuite-sdf-auth
~/netsuite-sdf-auth/netsuite-sdf-auth.sh check
```
If you already have the PATH line from an earlier setup, add `$(brew --prefix openssl@3)/bin` to it.

### A2. Windows VM (PowerShell)
Install Git for Windows (it includes `openssl`), then:
```powershell
winget install OpenJS.NodeJS.LTS
winget install EclipseAdoptium.Temurin.21.JDK
```
Close and reopen PowerShell, then:
```powershell
npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli
git clone https://github.com/deancabansag/netsuite-sdf-auth $HOME\netsuite-sdf-auth
powershell -ExecutionPolicy Bypass -File $HOME\netsuite-sdf-auth\netsuite-sdf-auth.ps1 check
```

## Part B: once per company

### B1. Mac: make the key and a project
```bash
~/netsuite-sdf-auth/netsuite-sdf-auth.sh keygen --name acme
mkdir -p ~/netsuite-projects && cd ~/netsuite-projects
suitecloud project:create --type ACCOUNTCUSTOMIZATION --projectname acme-auth
```
The key and certificate are in `~/.netsuite-sdf-auth/acme/`. **Manual:** save `private.pem` in your password manager.

### B2. NetSuite, in each of SB1 to SB4 (manual)
1. Setup > Integration > OAuth 2.0 Client Credentials (M2M) Setup > Create New.
2. Pick your user, your role, and the application "SuiteCloud Development Integration".
3. Upload `~/.netsuite-sdf-auth/acme/public.pem` and copy the Certificate ID.

## Part C: Mac logins

Run once per sandbox, changing `N` and `CERT`:
```bash
N=1
CERT=paste_certificate_id_here
cd ~/netsuite-projects/acme-auth
~/netsuite-sdf-auth/netsuite-sdf-auth.sh setup --name acme --authid acme-sb$N --account 1234567_SB$N --certificateid $CERT
```
The first run creates a passkey and keeps it in the Keychain.

Day to day, from the project folder:
```bash
~/netsuite-sdf-auth/netsuite-sdf-auth.sh run account:manageauth --list
~/netsuite-sdf-auth/netsuite-sdf-auth.sh run account:setup:ci --select acme-sb2
~/netsuite-sdf-auth/netsuite-sdf-auth.sh run project:validate --server
```

## Part D: cloud environment

In the cloud environment's settings, add two environment variables. Run one line, paste (**manual**), then run the next.

`SUITECLOUD_CI_PASSKEY`:
```bash
security find-generic-password -s netsuite-sdf-auth -w | tr -d '\n' | pbcopy
```
`SUITECLOUD_CI_P12_B64`:
```bash
base64 -i ~/.suitecloud-sdk/credentials_ci.p12 | tr -d '\n' | pbcopy
```
The login file holds your private key, so anything that can read the environment can act in NetSuite with that role. The environment needs `*.netsuite.com` allowed, and a setup step that writes `SUITECLOUD_CI_P12_B64` back to `~/.suitecloud-sdk/credentials_ci.p12`. The scripts in this repo don't do that step.

**More than one company:** the scripts keep every login in that one file, so uploading it sends all of them. Before the first `setup` for another company, set the first company's file aside and give each company its own passkey:
```bash
mv -n ~/.suitecloud-sdk/credentials_ci.p12 ~/.suitecloud-sdk/credentials_ci.acme.p12
export SUITECLOUD_CI_PASSKEY="$(openssl rand -hex 32)"   # save it in your password manager
```
To work with a company again, copy its `.p12` back to `credentials_ci.p12` and set `SUITECLOUD_CI_PASSKEY` to its passkey.

## Part E: Windows VM

**Manual:** copy `private.pem` to `%USERPROFILE%\.netsuite-sdf-auth\acme\` through your password manager or an RDP drive. Not by email, chat or git.

```powershell
$tool = "$HOME\netsuite-sdf-auth\netsuite-sdf-auth.ps1"
mkdir $HOME\netsuite-projects -Force; cd $HOME\netsuite-projects
suitecloud project:create --type ACCOUNTCUSTOMIZATION --projectname acme-auth
cd acme-auth
$N = 1
$CERT = "paste_certificate_id_here"
powershell -ExecutionPolicy Bypass -File $tool setup --name acme --authid "acme-sb$N" --account "1234567_SB$N" --certificateid $CERT
```
Repeat the last three lines for each sandbox. Then delete the copied `private.pem`.

## Production (only if needed)

A production login can change live data. Use a separate key, keep it on the Mac, and keep its login file apart from the sandbox one (see "More than one company", treating `acmeprod` as another company).
```bash
~/netsuite-sdf-auth/netsuite-sdf-auth.sh keygen --name acmeprod
cd ~/netsuite-projects/acme-auth
~/netsuite-sdf-auth/netsuite-sdf-auth.sh setup --name acmeprod --authid acme-prod --account 1234567 --certificateid paste_certificate_id_here
```

## Later
- Certificates last two years at most. See "Rotating a certificate" in the README.
- A sandbox refresh clears the mapping: repeat B2, Part C and Part D for that sandbox.
