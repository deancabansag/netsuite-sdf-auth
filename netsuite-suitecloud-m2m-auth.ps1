# NetSuite SuiteCloud M2M Authorization Helper (OAuth 2.0 client credentials) for Windows.
# Works in Windows PowerShell 5.1 and PowerShell 7. No param() block on purpose:
# options are passed through as typed, so they match the macOS script.

$ErrorActionPreference = 'Stop'

$HomeDir = if ($env:NETSUITE_SUITECLOUD_M2M_AUTH_HOME) { $env:NETSUITE_SUITECLOUD_M2M_AUTH_HOME } else { Join-Path $HOME '.netsuite-suitecloud-m2m-auth' }
$PasskeyFile = Join-Path $HomeDir 'passkey.dpapi'

function Fail([string]$Message) {
    [Console]::Error.WriteLine("Error: $Message")
    exit 1
}

function Show-Usage {
    @'
Usage: netsuite-suitecloud-m2m-auth.ps1 <command> [options]

  check                        Show whether the required tools are installed
  keygen  [--name N] [--days D]
                               Create a private key and the certificate to upload
  setup   --authid ID --account ACCT --certificateid CID
          [--privatekeypath PATH] [--name N] [--project DIR] [--domain D]
                               Register an auth ID with SuiteCloud CLI
  run     <suitecloud args>    Run any suitecloud command in machine-to-machine mode

The passkey is taken from SUITECLOUD_CI_PASSKEY if set. Otherwise one is
generated once and saved encrypted for your Windows user (DPAPI).
'@
}

function Find-OpenSsl {
    $cmd = Get-Command openssl -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($git) {
        $candidate = Join-Path (Split-Path (Split-Path $git.Source)) 'usr\bin\openssl.exe'
        if (Test-Path $candidate) { return $candidate }
    }
    return $null
}

function Test-Tool([string]$Name) {
    [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Protect-Path([string]$Path) {
    # Windows only: drop inherited permissions and leave the current user as the sole reader.
    if ($env:OS -ne 'Windows_NT') { return }
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $grant = if (Test-Path $Path -PathType Container) { "*${sid}:(OI)(CI)F" } else { "*${sid}:F" }
    & icacls $Path /inheritance:r /grant:r $grant | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail "Could not restrict permissions on $Path" }
}

function ConvertTo-Plain([Security.SecureString]$Secure) {
    (New-Object Net.NetworkCredential('', $Secure)).Password
}

function Get-Passkey([switch]$Create) {
    if ($env:SUITECLOUD_CI_PASSKEY) {
        $passkey = $env:SUITECLOUD_CI_PASSKEY
    }
    elseif (Test-Path $PasskeyFile) {
        $passkey = ConvertTo-Plain (ConvertTo-SecureString ((Get-Content $PasskeyFile -Raw).Trim()))
    }
    else {
        if (-not $Create) { Fail "No passkey found. Run 'setup' first, or set SUITECLOUD_CI_PASSKEY." }
        $bytes = New-Object byte[] 32
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        $rng.GetBytes($bytes)
        $rng.Dispose()
        $passkey = -join ($bytes | ForEach-Object { $_.ToString('x2') })
        New-Item -ItemType Directory -Force -Path $HomeDir | Out-Null
        Protect-Path $HomeDir
        ConvertTo-SecureString $passkey -AsPlainText -Force | ConvertFrom-SecureString |
            Set-Content -Path $PasskeyFile -Encoding ASCII
        Write-Host "Created a new passkey and saved it encrypted in $PasskeyFile."
    }
    if ($passkey -notmatch '^[A-Za-z0-9]{32,100}$') { Fail 'The passkey must be 32 to 100 letters and digits.' }
    return $passkey
}

function Invoke-SuiteCloudCi([string]$Passkey, [string[]]$CliArgs) {
    $names = 'SUITECLOUD_CI', 'SUITECLOUD_CI_PASSKEY', 'SUITECLOUD_FALLBACK_PASSKEY'
    $saved = @{}
    foreach ($n in $names) { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
    try {
        $env:SUITECLOUD_CI = '1'
        $env:SUITECLOUD_CI_PASSKEY = $Passkey
        $env:SUITECLOUD_FALLBACK_PASSKEY = $null
        # Let the CLI's own stderr through without PowerShell treating it as a failure.
        $ErrorActionPreference = 'Continue'
        & suitecloud @CliArgs | Out-Host
        $script:ExitCode = $LASTEXITCODE
    }
    finally {
        foreach ($n in $names) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
    }
}

function Read-Options([string[]]$Tokens, [hashtable]$Options, [string]$Command) {
    for ($i = 0; $i -lt $Tokens.Count; $i += 2) {
        $flag = $Tokens[$i]
        $key = $flag -replace '^--', ''
        if ($flag -notlike '--*' -or -not $Options.ContainsKey($key)) { Fail "Unknown option for ${Command}: $flag" }
        if ($i + 1 -ge $Tokens.Count) { Fail "$flag needs a value." }
        $Options[$key] = $Tokens[$i + 1]
    }
    return $Options
}

function Assert-Name([string]$Name) {
    if ($Name -notmatch '^[A-Za-z0-9_-]+$') { Fail '--name may only contain letters, digits, - and _.' }
}

function Invoke-Check {
    $missing = $false
    foreach ($tool in 'node', 'java', 'suitecloud') {
        if (Test-Tool $tool) { "found    $tool" } else { "MISSING  $tool"; $missing = $true }
    }
    if (Find-OpenSsl) { 'found    openssl' } else { 'MISSING  openssl (install Git for Windows)'; $missing = $true }
    if (Test-Tool node) { "node $(node --version)  (SuiteCloud CLI asks for Node.js 24 LTS)" }
    if (Test-Tool java) {
        $ErrorActionPreference = 'Continue'
        $line = java -version 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match 'version' } | Select-Object -First 1
        "$line  (SuiteCloud CLI asks for JDK 17 or 21)"
    }
    if ($missing) { $script:ExitCode = 1 }
}

function Invoke-Keygen([string[]]$Tokens) {
    $o = Read-Options $Tokens @{ name = 'default'; days = '730' } 'keygen'
    Assert-Name $o.name
    if ($o.days -notmatch '^\d{1,3}$' -or [int]$o.days -lt 1 -or [int]$o.days -gt 730) {
        Fail "--days must be 1 to 730 (NetSuite's maximum is two years)."
    }
    $openssl = Find-OpenSsl
    if (-not $openssl) { Fail 'openssl was not found. Install Git for Windows, or add openssl to PATH.' }
    $dir = Join-Path $HomeDir $o.name
    $private = Join-Path $dir 'private.pem'
    $public = Join-Path $dir 'public.pem'
    if (Test-Path $private) { Fail "$private already exists. Use another --name to rotate." }
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Protect-Path $dir
    $ErrorActionPreference = 'Continue'
    & $openssl req -new -x509 -newkey rsa:4096 -nodes -sha256 `
        -sigopt rsa_padding_mode:pss -sigopt rsa_pss_saltlen:64 `
        -days $o.days -subj "/CN=netsuite-m2m-$($o.name)" `
        -keyout $private -out $public
    if ($LASTEXITCODE -ne 0) { Fail 'openssl failed.' }
    @"

Private key:  $private   (keep it secret)
Certificate:  $public    (upload this one)

In NetSuite: Setup > Integration > Manage Authentication >
OAuth 2.0 Client Credentials (M2M) Setup > Create New.
Pick the entity and role, choose the application
"SuiteCloud Development Integration", upload public.pem, and copy the Certificate ID.
"@
}

function Invoke-Setup([string[]]$Tokens) {
    $o = Read-Options $Tokens @{
        authid = ''; account = ''; certificateid = ''; privatekeypath = ''
        name = 'default'; project = (Get-Location).Path; domain = ''
    } 'setup'
    foreach ($required in 'authid', 'account', 'certificateid') {
        if (-not $o[$required]) { Fail "--$required is required." }
    }
    Assert-Name $o.name
    $key = if ($o.privatekeypath) { $o.privatekeypath } else { Join-Path (Join-Path $HomeDir $o.name) 'private.pem' }
    if (-not (Test-Path $key -PathType Leaf)) { Fail "Private key not found: $key (run 'keygen' first)." }
    $key = (Resolve-Path $key).ProviderPath
    if (-not (Test-Path $o.project -PathType Container)) { Fail "Project folder not found: $($o.project)" }
    if (-not (Test-Path (Join-Path $o.project 'suitecloud.config.js')) -and
        -not (Test-Path (Join-Path $o.project 'manifest.xml'))) {
        Fail "$($o.project) is not an SDF project. Run this from one, or pass --project."
    }
    if (-not (Test-Tool suitecloud)) { Fail 'suitecloud is not installed or not on PATH.' }
    $passkey = Get-Passkey -Create
    $cli = @('account:setup:ci', '--authid', $o.authid, '--account', $o.account,
        '--certificateid', $o.certificateid, '--privatekeypath', $key)
    if ($o.domain) { $cli += '--domain', $o.domain }
    Push-Location $o.project
    try { Invoke-SuiteCloudCi $passkey $cli } finally { Pop-Location }
}

function Invoke-Run([string[]]$Tokens) {
    if (-not $Tokens) { Fail 'Give a suitecloud command, for example: run project:validate --server' }
    if (-not (Test-Tool suitecloud)) { Fail 'suitecloud is not installed or not on PATH.' }
    Invoke-SuiteCloudCi (Get-Passkey) $Tokens
}

$script:ExitCode = 0
$command = if ($args.Count) { $args[0] } else { 'help' }
[string[]]$rest = @($args | Select-Object -Skip 1)

switch ($command) {
    'check'  { Invoke-Check }
    'keygen' { Invoke-Keygen $rest }
    'setup'  { Invoke-Setup $rest }
    'run'    { Invoke-Run $rest }
    { $_ -in 'help', '-h', '--help' } { Show-Usage }
    default  { Show-Usage; Fail "Unknown command: $command" }
}
exit $script:ExitCode
