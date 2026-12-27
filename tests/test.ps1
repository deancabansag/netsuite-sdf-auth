# Runs the Windows script against a stand-in suitecloud command.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$script = Join-Path $root 'netsuite-suitecloud-m2m-auth.ps1'
$shell = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid())
$bin = Join-Path $tmp 'bin'; $project = Join-Path $tmp 'project'
New-Item -ItemType Directory -Force $bin, $project | Out-Null
Set-Content (Join-Path $project 'suitecloud.config.js') ''

$onWindows = $env:OS -eq 'Windows_NT'
if ($onWindows) {
    Set-Content (Join-Path $bin 'suitecloud.cmd') "@echo off`r`necho CI=%SUITECLOUD_CI% FALLBACK=%SUITECLOUD_FALLBACK_PASSKEY% ARGS=%*`r`nif defined STUB_EXIT exit /b %STUB_EXIT%"
}
else {
    Set-Content (Join-Path $bin 'suitecloud') "#!/bin/sh`necho `"CI=`$SUITECLOUD_CI FALLBACK=`$SUITECLOUD_FALLBACK_PASSKEY ARGS=`$*`"`nexit `${STUB_EXIT:-0}"
    chmod +x (Join-Path $bin 'suitecloud')
}
$env:PATH = $bin + [IO.Path]::PathSeparator + $env:PATH
$env:NETSUITE_SUITECLOUD_M2M_AUTH_HOME = Join-Path $tmp 'home dir'
$env:SUITECLOUD_CI_PASSKEY = $null
$env:SUITECLOUD_CI = $null
$env:SUITECLOUD_FALLBACK_PASSKEY = $null

function Run {
    $ErrorActionPreference = 'Continue'
    $out = & $shell -NoProfile -ExecutionPolicy Bypass -File $script @args 2>&1 | Out-String
    [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
}
function Check($condition, $label, $result) {
    if (-not $condition) { throw "FAIL: $label`n$($result.Out)" }
}

try {
    $r = Run run project:deploy; Check ($r.Code -ne 0) 'run without passkey' $r
    $r = Run keygen --name sb1; Check ($r.Code -eq 0) 'keygen' $r
    $r = Run keygen --name sb1; Check ($r.Code -ne 0) 'keygen must not overwrite' $r
    $r = Run keygen --name x --days 731; Check ($r.Code -ne 0) 'days limit' $r
    $r = Run setup --name sb1 --authid a1 --account 123_SB1 --certificateid cid --project $project
    # setup creates and stores the passkey (encrypted with DPAPI on Windows).
    Check ($r.Code -eq 0 -and $r.Out -match 'CI=1 ' -and $r.Out -match 'ARGS=account:setup:ci --authid a1 --account 123_SB1') 'setup' $r
    $r = Run run project:validate --server
    Check ($r.Code -eq 0 -and $r.Out -match 'ARGS=project:validate --server') 'run' $r
    $env:STUB_EXIT = '7'; $r = Run run project:deploy; $env:STUB_EXIT = $null
    Check ($r.Code -eq 7) 'exit code passthrough' $r
    $env:SUITECLOUD_CI_PASSKEY = 'short'; $r = Run run x; Check ($r.Code -ne 0) 'short passkey' $r
    'All PowerShell tests passed.'
    # CI exits with $LASTEXITCODE, which the last expected-failure case leaves non-zero.
    $global:LASTEXITCODE = 0
}
finally {
    Remove-Item -Recurse -Force $tmp
}
