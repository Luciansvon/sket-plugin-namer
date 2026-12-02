$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$audit = Get-Content (Join-Path $root '.bima/audit.json') -Raw | ConvertFrom-Json

foreach ($req in $audit.required_files) {
  $f = Join-Path $root $req
  if (!(Test-Path $f)) { throw "Missing required file: $req" }
  $bytes = [System.IO.File]::ReadAllBytes($f)
  if ($bytes.Length -gt $audit.max_file_bytes) { throw "File exceeds max_file_bytes: $req" }
}

# PNG toolbar icons have a binary signature containing CRLF.
Get-ChildItem -Path $root -Recurse -File | Where-Object Extension -ne '.png' | ForEach-Object {
  $raw = [System.IO.File]::ReadAllText($_.FullName)
  if ($raw.Contains("`r`n")) { throw "CRLF detected in $($_.FullName)" }
  if ($raw.Contains([char]0x2014)) { throw "Em dash detected in $($_.FullName)" }
}

Write-Output 'AUDIT_AND_LF_VERIFIED_OK'
