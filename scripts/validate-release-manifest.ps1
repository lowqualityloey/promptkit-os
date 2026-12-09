<#
.SYNOPSIS
Validate a consumer release-status manifest and every current-status owner block.

.DESCRIPTION
Reads exactly one consumer manifest (default docs/releases/*.json), validates
the fixed schema and lifecycle, then verifies that every status_owners Markdown
file carries a RELEASE-STATUS block whose six fields match the manifest.

Issue #897: README.md, docs/STATE.md, and the active release note
(docs/releases/<version>.md or v<version>.md) must be registered in
status_owners when they exist; CHECKLIST/docs-index/PROMPTKIT.md only when
present and status-projecting. Registered owners are also checked for
stale visible Current release:/Shipped:/Status: lines outside the managed
block (plain or bold/italic labels: **Status**:, **Status:**, __X__).
Visible lines are only enforced once the manifest status is published: a
candidate/approved/tagged manifest projects an in-flight version while
owners still name the last published release. The version-agreement and
unpublished-wording signals are evaluated independently. Historical notes
and docs/STATE-ARCHIVE.md are never scanned.

Issue #898: schema_version "2" adds release-evidence groups without
changing schema_version "1" behavior. A v1 manifest keeps the original
fixed key set and is never rewritten; v2 adds optional `waivers`,
`approval_recorded_at`, `source_published_at`, and `mirror_published_at`.
Waivers record WAIVED gates (never passed), approval_recorded_at makes a
same-instant approval/tag claim explicit, and the publication surfaces are
ordered source-then-mirror (mirror_url is a downstream replica). The
validator stays read-only; an approval-recording write helper is deferred
to a follow-up issue.

Read-only: never writes a file.

.PARAMETER Root
Project root. Default: current directory.

.PARAMETER Manifest
Manifest path relative to Root. When omitted, exactly one docs/releases/*.json
file must exist.

.PARAMETER PrintBlock
Validate manifest fields only, then print the canonical RELEASE-STATUS block.
Status-owner files are not read.

.EXAMPLE
pwsh -NoProfile -File scripts/validate-release-manifest.ps1 -Root .

Exit codes: 0 valid, 1 manifest/owner mismatch, 2 usage/input/parse error.
#>
param(
    [string]$Root = ".",
    [string]$Manifest = "",
    [switch]$PrintBlock,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ($Help) {
    @"
Usage: validate-release-manifest.ps1 [-Root PATH] [-Manifest PATH] [-PrintBlock]

  -Root PATH       Project root (default: current directory).
  -Manifest PATH   Manifest path relative to Root. When omitted, exactly one
                   docs/releases/*.json file must exist.
  -PrintBlock      Validate the manifest fields only, then print the canonical
                   RELEASE-STATUS block. Status-owner files are not read.
  -Help            Show this help.

Exit codes: 0 valid, 1 manifest/owner mismatch, 2 usage/input/parse error.
"@
    exit 0
}

if ($args.Count -gt 0) {
    [Console]::Error.WriteLine("ERROR: unknown argument: $($args[0])")
    exit 2
}

if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
    [Console]::Error.WriteLine("ERROR: root is not a directory: $Root")
    exit 2
}
try {
    $Root = (Resolve-Path -LiteralPath $Root).ProviderPath
} catch {
    [Console]::Error.WriteLine("ERROR: cannot resolve root: $Root")
    exit 2
}
$Root = $Root.TrimEnd([char[]]@([char]'/', [char]92))
if ($Root -eq "") { $Root = "/" }

$manifestRel = ""
$manifestPath = ""
if ($Manifest -ne "") {
    if ($Manifest.StartsWith("/") -or $Manifest.Contains([char]92) -or $Manifest.Contains("..") -or $Manifest.Contains("|")) {
        [Console]::Error.WriteLine("ERROR: -Manifest must be a relative path without .., backslash, or pipe: $Manifest")
        exit 2
    }
    $manifestRel = $Manifest
    if ($manifestRel.StartsWith("./")) { $manifestRel = $manifestRel.Substring(2) }
    if (-not $manifestRel.EndsWith(".json")) {
        [Console]::Error.WriteLine("ERROR: manifest path must end in .json: $manifestRel")
        exit 2
    }
    $manifestPath = Join-Path $Root $manifestRel
} else {
    $releaseDir = Join-Path $Root "docs/releases"
    $found = @()
    if (Test-Path -LiteralPath $releaseDir -PathType Container) {
        $found = @(Get-ChildItem -LiteralPath $releaseDir -Filter "*.json" -File -ErrorAction SilentlyContinue)
    }
    if ($found.Count -eq 0) {
        [Console]::Error.WriteLine("ERROR: no docs/releases/*.json manifest found; pass -Manifest or create one")
        exit 2
    }
    if ($found.Count -gt 1) {
        [Console]::Error.WriteLine("ERROR: multiple docs/releases/*.json manifests found; pass -Manifest")
        foreach ($f in $found) { [Console]::Error.WriteLine("  candidate: $($f.FullName)") }
        exit 2
    }
    $manifestPath = $found[0].FullName
    $manifestRel = "docs/releases/$($found[0].Name)"
}

$manifestParent = Split-Path -Parent $manifestPath
if ($manifestParent -and (Test-Path -LiteralPath $manifestParent -PathType Container)) {
    try {
        $resolvedManifestParent = [System.IO.Path]::GetFullPath($manifestParent)
        $rootPart = [System.IO.Path]::GetPathRoot($resolvedManifestParent)
        $relativeParent = $resolvedManifestParent.Substring($rootPart.Length)
        $parentSegments = $relativeParent.Split([char[]]@([char]'/', [char]92), [System.StringSplitOptions]::RemoveEmptyEntries)
        $currentParent = $rootPart
        foreach ($parentSegment in $parentSegments) {
            $currentParent = Join-Path $currentParent $parentSegment
            $parentItem = Get-Item -LiteralPath $currentParent -Force -ErrorAction Stop
            if ($parentItem.LinkType) {
                $linkTarget = $parentItem.ResolveLinkTarget($true)
                if ($null -eq $linkTarget) { throw "cannot resolve link" }
                $currentParent = $linkTarget.FullName
            }
        }
        $resolvedManifestParent = $currentParent
    } catch {
        [Console]::Error.WriteLine("ERROR: cannot resolve manifest parent: $manifestRel")
        exit 2
    }
    $rootPrefix = $Root.TrimEnd([char[]]@([char]'/', [char]92)) + [System.IO.Path]::DirectorySeparatorChar
    $inside = $resolvedManifestParent.Equals($Root, [System.StringComparison]::OrdinalIgnoreCase) -or $resolvedManifestParent.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)
    if (-not $inside) {
        [Console]::Error.WriteLine("ERROR: manifest parent resolves outside the project root: $manifestRel")
        exit 2
    }
}

$manifestItem = Get-Item -LiteralPath $manifestPath -Force -ErrorAction SilentlyContinue
if ($null -eq $manifestItem) {
    [Console]::Error.WriteLine("ERROR: manifest is missing or unreadable: $manifestRel")
    exit 2
}
if ($manifestItem.LinkType) {
    [Console]::Error.WriteLine("ERROR: manifest must not be a symlink: $manifestRel")
    exit 2
}
if (-not $manifestItem.PSIsContainer -and $manifestItem.Length -eq 0) {
    [Console]::Error.WriteLine("ERROR: manifest is empty: $manifestRel")
    exit 2
}
if ($manifestItem.Length -gt 1048576) {
    [Console]::Error.WriteLine("ERROR: manifest is larger than 1 MiB: $manifestRel")
    exit 2
}

$jsonText = ""
try {
    $jsonText = Get-Content -LiteralPath $manifestPath -Raw -ErrorAction Stop
} catch {
    [Console]::Error.WriteLine("ERROR: cannot read manifest: $manifestRel")
    exit 2
}
if ([string]::IsNullOrWhiteSpace($jsonText)) {
    [Console]::Error.WriteLine("ERROR: manifest is empty: $manifestRel")
    exit 2
}

# JSON keys and values are case-sensitive; ordinal dictionaries keep the
# PowerShell twin exact where a default hashtable is case-insensitive.
$M = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
$MTypes = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
$MWaivers = New-Object System.Collections.Generic.List[object]
try {
    $doc = [System.Text.Json.JsonDocument]::Parse($jsonText)
} catch {
    Write-Output ("MANIFEST_PARSE|{0}|-|{1}|correct the manifest JSON and re-run" -f $manifestRel, "invalid JSON")
    Write-Output ("FAILED|MANIFEST={0}|STATUS=|OWNERS=0|ERRORS=1" -f $manifestRel)
    exit 2
}
try {
    $rootEl = $doc.RootElement
    if ($rootEl.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
        Write-Output ("MANIFEST_PARSE|{0}|-|{1}|correct the manifest JSON and re-run" -f $manifestRel, "manifest root must be a JSON object")
        Write-Output ("FAILED|MANIFEST={0}|STATUS=|OWNERS=0|ERRORS=1" -f $manifestRel)
        exit 2
    }
    foreach ($prop in $rootEl.EnumerateObject()) {
        $name = $prop.Name
        if ($M.ContainsKey($name)) {
            throw "duplicate manifest key: $name"
        }
        switch ($prop.Value.ValueKind) {
            ([System.Text.Json.JsonValueKind]::String) {
                $M[$name] = $prop.Value.GetString()
                $MTypes[$name] = "string"
            }
            ([System.Text.Json.JsonValueKind]::Number) {
                $longValue = 0
                if ($prop.Value.TryGetInt64([ref]$longValue)) {
                    $M[$name] = $longValue
                    $MTypes[$name] = "number"
                } else {
                    $M[$name] = $prop.Value.GetDouble()
                    $MTypes[$name] = "float"
                }
            }
            ([System.Text.Json.JsonValueKind]::Array) {
                if ($name -eq "waivers") {
                    # Issue #898: the only nested object array in the schema.
                    # Parse strictly here so the flat type model stays intact.
                    $waiverItems = New-Object System.Collections.Generic.List[object]
                    foreach ($el in $prop.Value.EnumerateArray()) {
                        if ($waiverItems.Count -ge 50) {
                            throw "waivers may list at most 50 gates"
                        }
                        if ($el.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
                            throw "each waivers entry must be a JSON object"
                        }
                        $waiver = [ordered]@{}
                        foreach ($wp in $el.EnumerateObject()) {
                            if ($wp.Name -cnotin @('gate', 'status', 'reason', 'approved_by', 'approved_at', 'defer_to', 'evidence_ref')) {
                                throw "unknown waiver field: $($wp.Name)"
                            }
                            if ($waiver.Contains($wp.Name)) {
                                throw "duplicate waiver field: $($wp.Name)"
                            }
                            if ($wp.Value.ValueKind -ne [System.Text.Json.JsonValueKind]::String) {
                                throw "waiver field $($wp.Name) must be a JSON string"
                            }
                            $waiver[$wp.Name] = $wp.Value.GetString()
                        }
                        $waiverItems.Add($waiver)
                    }
                    $M[$name] = $waiverItems
                    $MWaivers = $waiverItems
                    $MTypes[$name] = "waivers"
                } else {
                    $items = @()
                    $allStrings = $true
                    foreach ($el in $prop.Value.EnumerateArray()) {
                        if ($el.ValueKind -eq [System.Text.Json.JsonValueKind]::String) {
                            $items += $el.GetString()
                        } else {
                            $allStrings = $false
                        }
                    }
                    $M[$name] = @($items)
                    if ($allStrings) { $MTypes[$name] = "array" } else { $MTypes[$name] = "array_other" }
                }
            }
            ([System.Text.Json.JsonValueKind]::True) {
                $M[$name] = $true
                $MTypes[$name] = "bool"
            }
            ([System.Text.Json.JsonValueKind]::False) {
                $M[$name] = $false
                $MTypes[$name] = "bool"
            }
            ([System.Text.Json.JsonValueKind]::Null) {
                $M[$name] = $null
                $MTypes[$name] = "null"
            }
            default {
                $M[$name] = $null
                $MTypes[$name] = "other"
            }
        }
    }
} catch {
    Write-Output ("MANIFEST_PARSE|{0}|-|{1}|correct the manifest JSON and re-run" -f $manifestRel, $_.Exception.Message)
    Write-Output ("FAILED|MANIFEST={0}|STATUS=|OWNERS=0|ERRORS=1" -f $manifestRel)
    exit 2
} finally {
    $doc.Dispose()
}

$requiredKeys = @(
    "schema_version", "repository", "version", "tag", "commit_sha", "status",
    "created_at", "approved_at", "tagged_at", "published_at", "approval_ref",
    "ci_run_url", "asset_path", "asset_size_bytes", "asset_sha256", "source_url",
    "mirror_url", "status_owners"
)
$allowedKeys = [System.Collections.Generic.Dictionary[string, bool]]::new([System.StringComparer]::Ordinal)
foreach ($k in $requiredKeys) { $allowedKeys[$k] = $true }
$schemaVersion = ""
if ($MTypes.ContainsKey("schema_version") -and $MTypes["schema_version"] -eq "string") {
    $schemaVersion = [string]$M["schema_version"]
}
if ($schemaVersion -eq "2") {
    foreach ($k in @("approval_recorded_at", "source_published_at", "mirror_published_at", "waivers")) {
        $allowedKeys[$k] = $true
    }
}
$stringKeys = @(
    "schema_version", "repository", "version", "tag", "commit_sha", "status",
    "created_at", "approved_at", "tagged_at", "published_at", "approval_ref",
    "ci_run_url", "asset_path", "asset_sha256", "source_url", "mirror_url",
    "approval_recorded_at", "source_published_at", "mirror_published_at"
)

$script:diagList = New-Object System.Collections.Generic.List[string]
$script:diagCount = 0
function Add-Diag {
    param([string]$Category, [string]$Path, [string]$Field, [string]$Message, [string]$Remedy)
    $script:diagCount++
    $script:diagList.Add(("{0}|{1}|{2}|{3}|{4}" -f $Category, $Path, $Field, $Message, $Remedy))
}

function Get-MValue {
    param([string]$Key)
    if ($M.ContainsKey($Key)) { return $M[$Key] }
    return $null
}
function Get-MString {
    param([string]$Key)
    $v = Get-MValue $Key
    if ($null -eq $v) { return "" }
    return [string]$v
}
function Get-MType {
    param([string]$Key)
    if ($MTypes.ContainsKey($Key)) { return [string]$MTypes[$Key] }
    return ""
}

foreach ($k in $requiredKeys) {
    if ((Get-MType $k) -eq "") {
        Add-Diag "MANIFEST_FIELD" $manifestRel $k "missing required field" "add $k to the manifest"
    }
}
foreach ($k in @($M.Keys)) {
    if (-not $allowedKeys.ContainsKey([string]$k)) {
        Add-Diag "MANIFEST_FIELD" $manifestRel ([string]$k) "unknown field" "remove unknown fields; schema_version 1 has a fixed key set and schema_version 2 adds only approval_recorded_at, source_published_at, mirror_published_at, and waivers"
    }
}
foreach ($k in $stringKeys) {
    $t = Get-MType $k
    if ($t -ne "" -and $t -ne "string") {
        Add-Diag "MANIFEST_FIELD" $manifestRel $k "must be a JSON string" "quote the value as a string"
    }
}
$sizeType = Get-MType "asset_size_bytes"
if ($sizeType -ne "" -and $sizeType -ne "number") {
    Add-Diag "MANIFEST_FIELD" $manifestRel "asset_size_bytes" "must be a JSON integer" "use an unquoted non-negative integer"
}
$ownersType = Get-MType "status_owners"
if ($ownersType -ne "" -and $ownersType -ne "array") {
    Add-Diag "MANIFEST_FIELD" $manifestRel "status_owners" "must be a JSON array of strings" 'use ["README.md", "docs/STATE.md"]'
}
$waiversType = Get-MType "waivers"
if ($waiversType -ne "" -and $waiversType -ne "waivers") {
    Add-Diag "MANIFEST_FIELD" $manifestRel "waivers" "must be a JSON array of waiver objects" 'use [{ "gate": "W1", "status": "waived", ... }]'
}

function Test-ControlOrPipe {
    param([string]$Value)
    return ($Value -match "[\r\n\t|]")
}
foreach ($k in $stringKeys) {
    if ((Get-MType $k) -eq "string" -and (Test-ControlOrPipe (Get-MString $k))) {
        Add-Diag "MANIFEST_FIELD" $manifestRel $k "must not contain a newline, tab, or pipe" "use a single-line value"
    }
}

function Test-Semver {
    param([string]$Value)
    return ($Value -match '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$')
}
function Test-RelativeMarkdownPath {
    param([string]$Value)
    if ([string]::IsNullOrEmpty($Value)) { return $false }
    if ($Value.StartsWith("/") -or $Value.Contains([char]92) -or $Value.Contains("|") -or -not $Value.EndsWith(".md")) { return $false }
    foreach ($seg in $Value.Split("/")) {
        if ($seg -eq "" -or $seg -eq "." -or $seg -eq "..") { return $false }
    }
    return $true
}
function Test-RelativeAssetPath {
    param([string]$Value)
    if ([string]::IsNullOrEmpty($Value)) { return $false }
    if ($Value.StartsWith("/") -or $Value.Contains([char]92) -or $Value.Contains("|")) { return $false }
    foreach ($seg in $Value.Split("/")) {
        if ($seg -eq "" -or $seg -eq "." -or $seg -eq "..") { return $false }
    }
    return $true
}
function Test-HttpsUrl {
    param([string]$Value)
    return ($Value -match '^https://[^\s|]+$')
}
function Test-UtcTimestamp {
    param([string]$Value)
    if ($Value -notmatch '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$') { return $false }
    $dt = [datetime]::MinValue
    $ok = [datetime]::TryParseExact(
        $Value,
        "yyyy-MM-ddTHH:mm:ssZ",
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal,
        [ref]$dt
    )
    return $ok
}
function ConvertTo-Utc {
    param([string]$Value)
    $dt = [datetime]::MinValue
    [void][datetime]::TryParseExact(
        $Value,
        "yyyy-MM-ddTHH:mm:ssZ",
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal,
        [ref]$dt
    )
    return $dt
}
# Issue #898: approval_ref and waiver evidence_ref must point at a human
# authorization record, not a bare word such as "owner". Accepted forms are
# an https URL, a #123 issue/PR reference, owner/repo#123, or a repository-
# relative .md path with an optional #anchor. Existence is not checked: the
# validator is offline and treats recorded evidence as a declaration.
function Test-EvidenceRef {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    if ($Value -cmatch '^https://[^\s|]+$') { return $true }
    if ($Value -cmatch '^#[0-9]+$') { return $true }
    if ($Value -cmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[0-9]+$') { return $true }
    if ($Value -cmatch '^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*\.md(#[A-Za-z0-9_.:-]+)?$') { return $true }
    return $false
}
function Test-CleanWaiverText {
    param([string]$Value)
    return ($Value -notmatch "[\x00-\x1f\x7f]")
}
# SemVer precedence comparison (build metadata ignored). Returns -1, 0, or 1
# for A < B, equal, or greater.
function Compare-Semver {
    param([string]$A, [string]$B)
    $aCore = ($A -split '-', 2)[0]
    $bCore = ($B -split '-', 2)[0]
    $aCore = ($aCore -split '\+', 2)[0]
    $bCore = ($bCore -split '\+', 2)[0]
    $aPre = ''
    $bPre = ''
    if ($A.Contains('-')) { $aPre = ($A.Substring($A.IndexOf('-') + 1) -split '\+', 2)[0] }
    if ($B.Contains('-')) { $bPre = ($B.Substring($B.IndexOf('-') + 1) -split '\+', 2)[0] }
    $aParts = $aCore.Split('.')
    $bParts = $bCore.Split('.')
    for ($i = 0; $i -lt 3; $i++) {
        $av = [int64]0; $bv = [int64]0
        if ($i -lt $aParts.Length) { [void][int64]::TryParse($aParts[$i], [ref]$av) }
        if ($i -lt $bParts.Length) { [void][int64]::TryParse($bParts[$i], [ref]$bv) }
        if ($av -lt $bv) { return -1 }
        if ($av -gt $bv) { return 1 }
    }
    if ($aPre -eq '' -and $bPre -eq '') { return 0 }
    if ($aPre -eq '') { return 1 }
    if ($bPre -eq '') { return -1 }
    $aIds = $aPre.Split('.')
    $bIds = $bPre.Split('.')
    $max = [Math]::Max($aIds.Length, $bIds.Length)
    for ($i = 0; $i -lt $max; $i++) {
        if ($i -ge $aIds.Length) { return -1 }
        if ($i -ge $bIds.Length) { return 1 }
        $ai = $aIds[$i]; $bi = $bIds[$i]
        $aNum = $ai -match '^[0-9]+$'
        $bNum = $bi -match '^[0-9]+$'
        if ($aNum -and $bNum) {
            $an = [int64]$ai; $bn = [int64]$bi
            if ($an -lt $bn) { return -1 }
            if ($an -gt $bn) { return 1 }
        } elseif ($aNum) {
            return -1
        } elseif ($bNum) {
            return 1
        } else {
            $cmp = [string]::CompareOrdinal($ai, $bi)
            if ($cmp -lt 0) { return -1 }
            if ($cmp -gt 0) { return 1 }
        }
    }
    return 0
}
function Test-WaiverGate {
    param([string]$Value)
    return ($Value -match '^[A-Za-z0-9_.:-]{1,64}$')
}

if ((Get-MType "schema_version") -eq "string") {
    if ($schemaVersion -notin @("1", "2")) {
        Add-Diag "MANIFEST_FIELD" $manifestRel "schema_version" "must be 1 or 2" 'keep historical manifests at "1"; use "2" only for waivers or split publication timestamps'
    }
}
if ((Get-MType "repository") -eq "string") {
    if ((Get-MString "repository") -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') {
        Add-Diag "MANIFEST_FIELD" $manifestRel "repository" "must be owner/name" "use the GitHub owner/name pair"
    }
}
$versionValue = Get-MString "version"
if ((Get-MType "version") -eq "string" -and -not (Test-Semver $versionValue)) {
    Add-Diag "MANIFEST_FIELD" $manifestRel "version" "must be a semantic version" "use MAJOR.MINOR.PATCH with optional prerelease/build"
}
$manifestStem = [System.IO.Path]::GetFileNameWithoutExtension($manifestRel)
if ((Get-MType "version") -eq "string" -and $versionValue -ne "" -and $manifestStem -ne $versionValue) {
    Add-Diag "MANIFEST_FIELD" $manifestRel "version" ("manifest filename stem '{0}' must equal version '{1}'" -f $manifestStem, $versionValue) ("rename the manifest to docs/releases/{0}.json or update version" -f $versionValue)
}
$commitValue = Get-MString "commit_sha"
if ((Get-MType "commit_sha") -eq "string" -and $commitValue -notmatch '^[0-9a-f]{40}([0-9a-f]{24})?$') {
    Add-Diag "MANIFEST_FIELD" $manifestRel "commit_sha" "must be a lowercase 40- or 64-character SHA" "record the full commit SHA"
}
$statusValue = Get-MString "status"
$statusValid = $false
if ((Get-MType "status") -eq "string") {
    if ($statusValue -cin @("candidate", "approved", "tagged", "published")) {
        $statusValid = $true
    } else {
        Add-Diag "MANIFEST_FIELD" $manifestRel "status" "must be candidate, approved, tagged, or published" "use one lifecycle status"
    }
}
$tagValue = Get-MString "tag"
if ((Get-MType "tag") -eq "string" -and $tagValue -ne "" -and $tagValue -ne ("v" + $versionValue)) {
    Add-Diag "MANIFEST_FIELD" $manifestRel "tag" "must equal v followed by version" "set tag to v plus the version"
}
foreach ($k in @("created_at", "approved_at", "tagged_at", "published_at", "approval_recorded_at", "source_published_at", "mirror_published_at")) {
    $v = Get-MString $k
    if ((Get-MType $k) -eq "string" -and $v -ne "" -and -not (Test-UtcTimestamp $v)) {
        Add-Diag "MANIFEST_FIELD" $manifestRel $k "must be a real UTC timestamp YYYY-MM-DDTHH:MM:SSZ" "use an exact UTC timestamp"
    }
}
foreach ($k in @("ci_run_url", "source_url", "mirror_url")) {
    $v = Get-MString $k
    if ((Get-MType $k) -eq "string" -and $v -ne "" -and -not (Test-HttpsUrl $v)) {
        Add-Diag "MANIFEST_FIELD" $manifestRel $k "must be an https URL" "record an https URL"
    }
}
$assetPathValue = Get-MString "asset_path"
if ((Get-MType "asset_path") -eq "string" -and $assetPathValue -ne "" -and -not (Test-RelativeAssetPath $assetPathValue)) {
    Add-Diag "MANIFEST_FIELD" $manifestRel "asset_path" "must be a relative path without .., backslash, or pipe" "record a repository-relative asset path"
}
$assetSizeValue = Get-MString "asset_size_bytes"
if ($sizeType -eq "number" -and ($assetSizeValue -notmatch '^[0-9]{1,15}$')) {
    Add-Diag "MANIFEST_FIELD" $manifestRel "asset_size_bytes" "must be a non-negative integer of at most 15 digits" "record the asset size in bytes"
}
$assetShaValue = Get-MString "asset_sha256"
if ((Get-MType "asset_sha256") -eq "string" -and $assetShaValue -ne "" -and $assetShaValue -notmatch '^[0-9a-f]{64}$') {
    Add-Diag "MANIFEST_FIELD" $manifestRel "asset_sha256" "must be a lowercase SHA-256" "record the full SHA-256"
}

$owners = @()
if ($ownersType -eq "array") {
    $rawOwners = @(Get-MValue "status_owners")
    if ($rawOwners.Count -eq 0) {
        Add-Diag "MANIFEST_FIELD" $manifestRel "status_owners" "must name at least one Markdown owner" "add every file that projects current release status"
    }
    $seenOwners = @{}
    foreach ($owner in $rawOwners) {
        if (-not ($owner -is [string])) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "status_owners" "array entries must be strings" "list root-relative Markdown paths"
            continue
        }
        $owners += [string]$owner
        if (-not (Test-RelativeMarkdownPath ([string]$owner))) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "status_owners" "invalid Markdown path: $owner" "use a root-relative .md path without .. or pipe"
        }
        if ($seenOwners.ContainsKey([string]$owner)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "status_owners" "duplicate owner path: $owner" "list each status owner once"
        } else {
            $seenOwners[[string]$owner] = $true
        }
    }
}
$ownerCount = $owners.Count


if ($statusValid) {
    $createdAt = Get-MString "created_at"
    $approvedAt = Get-MString "approved_at"
    $taggedAt = Get-MString "tagged_at"
    $publishedAt = Get-MString "published_at"
    $approvalRef = Get-MString "approval_ref"
    $ciRunUrl = Get-MString "ci_run_url"
    $sourceUrl = Get-MString "source_url"
    $mirrorUrl = Get-MString "mirror_url"

    if ($createdAt -ne "" -and (Test-UtcTimestamp $createdAt)) {
        # valid
    } else {
        Add-Diag "MANIFEST_FIELD" $manifestRel "created_at" "required for every lifecycle status" "record when the candidate was created"
    }

    switch -CaseSensitive ($statusValue) {
        "candidate" {
            if ($approvedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approved_at" "must be empty at candidate" "clear approved_at until approval" }
            if ($taggedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "tagged_at" "must be empty at candidate" "clear tagged_at until tagging" }
            if ($publishedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "published_at" "must be empty at candidate" "clear published_at until publication" }
            if ($approvalRef -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approval_ref" "must be empty at candidate" "clear approval_ref until approval" }
            if ($ciRunUrl -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "ci_run_url" "must be empty at candidate" "clear ci_run_url until tagging" }
            if ($sourceUrl -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "source_url" "must be empty at candidate" "clear source_url until tagging" }
            if ($mirrorUrl -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_url" "must be empty at candidate" "clear mirror_url until publication" }
            if ($assetPathValue -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_path" "must be empty before publication" "clear asset_path until publication" }
            if ($assetSizeValue -ne "0") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_size_bytes" "must be 0 before publication" "set asset_size_bytes to 0" }
            if ($assetShaValue -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_sha256" "must be empty before publication" "clear asset_sha256 until publication" }
        }
        "approved" {
            if ($approvedAt -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approved_at" "required at approved" "record the approval timestamp" }
            if ($approvalRef -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approval_ref" "required at approved" "record the human approval reference" }
            if ($taggedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "tagged_at" "must be empty at approved" "clear tagged_at until tagging" }
            if ($publishedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "published_at" "must be empty at approved" "clear published_at until publication" }
            if ($ciRunUrl -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "ci_run_url" "must be empty at approved" "clear ci_run_url until tagging" }
            if ($sourceUrl -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "source_url" "must be empty at approved" "clear source_url until tagging" }
            if ($mirrorUrl -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_url" "must be empty at approved" "clear mirror_url until publication" }
            if ($assetPathValue -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_path" "must be empty before publication" "clear asset_path until publication" }
            if ($assetSizeValue -ne "0") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_size_bytes" "must be 0 before publication" "set asset_size_bytes to 0" }
            if ($assetShaValue -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_sha256" "must be empty before publication" "clear asset_sha256 until publication" }
        }
        "tagged" {
            if ($approvedAt -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approved_at" "required at tagged" "record the approval timestamp" }
            if ($taggedAt -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "tagged_at" "required at tagged" "record the tag timestamp" }
            if ($approvalRef -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approval_ref" "required at tagged" "record the human approval reference" }
            if ($tagValue -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "tag" "required at tagged" "set tag to v plus the version" }
            if ($ciRunUrl -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "ci_run_url" "required at tagged" "record the CI run URL" }
            if ($sourceUrl -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "source_url" "required at tagged" "record the tag source URL" }
            if ($publishedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "published_at" "must be empty at tagged" "clear published_at until publication" }
            if ($assetPathValue -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_path" "must be empty before publication" "clear asset_path until publication" }
            if ($assetSizeValue -ne "0") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_size_bytes" "must be 0 before publication" "set asset_size_bytes to 0" }
            if ($assetShaValue -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_sha256" "must be empty before publication" "clear asset_sha256 until publication" }
        }
        "published" {
            if ($approvedAt -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approved_at" "required at published" "record the approval timestamp" }
            if ($taggedAt -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "tagged_at" "required at published" "record the tag timestamp" }
            if ($publishedAt -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "published_at" "required at published" "record the publication timestamp" }
            if ($approvalRef -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approval_ref" "required at published" "record the human approval reference" }
            if ($tagValue -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "tag" "required at published" "set tag to v plus the version" }
            if ($ciRunUrl -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "ci_run_url" "required at published" "record the CI run URL" }
            if ($sourceUrl -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "source_url" "required at published" "record the source URL" }
            if ($assetPathValue -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_path" "required at published" "record the asset path" }
            if ($assetSizeValue -match '^[0-9]{1,15}$' -and [int64]$assetSizeValue -gt 0) {
                # valid
            } else {
                Add-Diag "MANIFEST_FIELD" $manifestRel "asset_size_bytes" "must be greater than 0 at published" "record the published asset size"
            }
            if ($assetShaValue -eq "") { Add-Diag "MANIFEST_FIELD" $manifestRel "asset_sha256" "required at published" "record the asset SHA-256" }
        }
    }

    if ($createdAt -ne "" -and $approvedAt -ne "" -and (Test-UtcTimestamp $createdAt) -and (Test-UtcTimestamp $approvedAt)) {
        if ((ConvertTo-Utc $approvedAt) -lt (ConvertTo-Utc $createdAt)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "approved_at" "must not precede created_at" "correct the lifecycle timestamps"
        }
    }
    if ($approvedAt -ne "" -and $taggedAt -ne "" -and (Test-UtcTimestamp $approvedAt) -and (Test-UtcTimestamp $taggedAt)) {
        if ((ConvertTo-Utc $taggedAt) -lt (ConvertTo-Utc $approvedAt)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "tagged_at" "must not precede approved_at" "correct the lifecycle timestamps"
        }
    }
    if ($taggedAt -ne "" -and $publishedAt -ne "" -and (Test-UtcTimestamp $taggedAt) -and (Test-UtcTimestamp $publishedAt)) {
        if ((ConvertTo-Utc $publishedAt) -lt (ConvertTo-Utc $taggedAt)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "published_at" "must not precede tagged_at" "correct the lifecycle timestamps"
        }
    }
}

# --- Issue #898: schema_version 2 release-evidence groups -------------------
# v1 keeps the original fixed key set and behavior; every rule below applies
# only when schema_version is exactly "2".
$waiverCount = 0
$waiverGates = @()
$waiverDefers = @()
if ($schemaVersion -eq "2" -and $statusValid) {
    $approvalRecordedAt = Get-MString "approval_recorded_at"
    $sourcePublishedAt = Get-MString "source_published_at"
    $mirrorPublishedAt = Get-MString "mirror_published_at"
    $waiverItems = @()
    if ($waiversType -eq "waivers") { $waiverItems = $MWaivers }

    if ($statusValue -ceq "candidate") {
        if ($approvalRecordedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "approval_recorded_at" "must be empty at candidate" "clear approval_recorded_at until approval" }
        if ($sourcePublishedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "source_published_at" "must be empty at candidate" "clear source_published_at until publication" }
        if ($mirrorPublishedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_published_at" "must be empty at candidate" "clear mirror_published_at until publication" }
        if ($waiverItems.Count -gt 0) { Add-Diag "MANIFEST_FIELD" $manifestRel "waivers" "must be empty at candidate" "record waivers only after the release is approved" }
    }
    if ($statusValue -cin @("approved", "tagged")) {
        if ($sourcePublishedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "source_published_at" "must be empty before publication" "clear source_published_at until publication" }
        if ($mirrorPublishedAt -ne "") { Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_published_at" "must be empty before publication" "clear mirror_published_at until publication" }
    }

    # Approval provenance: the reference must point at human authorization
    # evidence, not a bare "owner" label.
    if ($approvalRef -ne "" -and -not (Test-EvidenceRef $approvalRef)) {
        Add-Diag "MANIFEST_FIELD" $manifestRel "approval_ref" "must reference human authorization evidence (https URL, #123, owner/repo#123, or a relative .md path)" "record the approval comment, decision record, or PR link, not a bare owner label"
    }

    # approval_recorded_at: when the approval and the tag share one recorded
    # instant, the same-event claim must be explicit. A backfilled approved_at
    # cannot satisfy this because approval_recorded_at would not equal it.
    if ($approvedAt -ne "" -and $taggedAt -ne "" -and $approvedAt -eq $taggedAt) {
        if ($approvalRecordedAt -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "approval_recorded_at" "required when approved_at equals tagged_at (same recorded approval event)" "record approval_recorded_at at approval time; a backfilled approved_at is not an observed approval time"
        } elseif ($approvalRecordedAt -ne $approvedAt) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "approval_recorded_at" "must equal approved_at when approved_at equals tagged_at" "record the approval and tag from the same event, or correct the approval timestamp"
        }
    }
    if ($approvalRecordedAt -ne "" -and $approvedAt -ne "" -and (Test-UtcTimestamp $approvalRecordedAt) -and (Test-UtcTimestamp $approvedAt)) {
        if ((ConvertTo-Utc $approvalRecordedAt) -lt (ConvertTo-Utc $approvedAt)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "approval_recorded_at" "must not precede approved_at" "record the approval before or at the approval instant"
        }
    }

    # Publication surfaces. mirror_url is a downstream replica of source_url,
    # so a mirror timestamp may follow the source timestamp but never precede it.
    if ($statusValue -ceq "published") {
        if ($sourceUrl -ne "" -and $sourcePublishedAt -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "source_published_at" "required at published when source_url is recorded" "record when the source surface went live"
        }
        if ($mirrorUrl -ne "" -and $mirrorPublishedAt -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_published_at" "required at published when mirror_url is recorded" "record when the mirror replica went live"
        }
        if ($sourcePublishedAt -ne "" -and $taggedAt -ne "" -and (Test-UtcTimestamp $sourcePublishedAt) -and (Test-UtcTimestamp $taggedAt)) {
            if ((ConvertTo-Utc $sourcePublishedAt) -lt (ConvertTo-Utc $taggedAt)) { Add-Diag "MANIFEST_FIELD" $manifestRel "source_published_at" "must not precede tagged_at" "correct the publication timestamp" }
        }
        if ($mirrorPublishedAt -ne "" -and $taggedAt -ne "" -and (Test-UtcTimestamp $mirrorPublishedAt) -and (Test-UtcTimestamp $taggedAt)) {
            if ((ConvertTo-Utc $mirrorPublishedAt) -lt (ConvertTo-Utc $taggedAt)) { Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_published_at" "must not precede tagged_at" "correct the publication timestamp" }
        }
        if ($sourcePublishedAt -ne "" -and $approvedAt -ne "" -and (Test-UtcTimestamp $sourcePublishedAt) -and (Test-UtcTimestamp $approvedAt)) {
            if ((ConvertTo-Utc $sourcePublishedAt) -lt (ConvertTo-Utc $approvedAt)) { Add-Diag "MANIFEST_FIELD" $manifestRel "source_published_at" "must not precede approved_at (publication before approval)" "correct the publication or approval timestamp" }
        }
        if ($mirrorPublishedAt -ne "" -and $approvedAt -ne "" -and (Test-UtcTimestamp $mirrorPublishedAt) -and (Test-UtcTimestamp $approvedAt)) {
            if ((ConvertTo-Utc $mirrorPublishedAt) -lt (ConvertTo-Utc $approvedAt)) { Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_published_at" "must not precede approved_at (publication before approval)" "correct the publication or approval timestamp" }
        }
        if ($sourcePublishedAt -ne "" -and $mirrorPublishedAt -ne "" -and (Test-UtcTimestamp $sourcePublishedAt) -and (Test-UtcTimestamp $mirrorPublishedAt)) {
            if ((ConvertTo-Utc $mirrorPublishedAt) -lt (ConvertTo-Utc $sourcePublishedAt)) {
                Add-Diag "MANIFEST_FIELD" $manifestRel "mirror_published_at" "must not precede source_published_at (mirror_url is a downstream replica of source_url)" "record the mirror publication after the source publication"
            }
        }
        # published_at remains the publication completion instant: when explicit
        # surfaces are recorded it must equal the latest of them.
        $hasSurface = $false
        $latestSurface = ""
        if ($sourcePublishedAt -ne "" -and (Test-UtcTimestamp $sourcePublishedAt)) {
            $hasSurface = $true
            $latestSurface = $sourcePublishedAt
        }
        if ($mirrorPublishedAt -ne "" -and (Test-UtcTimestamp $mirrorPublishedAt)) {
            $hasSurface = $true
            if ($latestSurface -eq "" -or (ConvertTo-Utc $mirrorPublishedAt) -gt (ConvertTo-Utc $latestSurface)) { $latestSurface = $mirrorPublishedAt }
        }
        if ($hasSurface -and $publishedAt -ne "" -and (Test-UtcTimestamp $publishedAt) -and $publishedAt -ne $latestSurface) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "published_at" "must equal the latest declared publication surface ($latestSurface) when source/mirror timestamps are recorded" "set published_at to the completion instant of the published surfaces"
        }
    }

    # Structured waivers. Every field is required; status must be exactly
    # waived; gates are unique; defer_to must be a later semantic version;
    # waiver approved_at must not be later than manifest approved_at.
    $waiverIndex = 0
    $seenWaivers = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($w in $waiverItems) {
        $waiverIndex++
        $wGate = if ($w.Contains("gate")) { [string]$w["gate"] } else { "" }
        $wStatus = if ($w.Contains("status")) { [string]$w["status"] } else { "" }
        $wReason = if ($w.Contains("reason")) { [string]$w["reason"] } else { "" }
        $wApprovedBy = if ($w.Contains("approved_by")) { [string]$w["approved_by"] } else { "" }
        $wApprovedAt = if ($w.Contains("approved_at")) { [string]$w["approved_at"] } else { "" }
        $wDeferTo = if ($w.Contains("defer_to")) { [string]$w["defer_to"] } else { "" }
        $wEvidenceRef = if ($w.Contains("evidence_ref")) { [string]$w["evidence_ref"] } else { "" }
        $labelGate = if ($wGate -ne "") { $wGate } else { "#$waiverIndex" }
        $label = "waivers[$labelGate]"
        if ($wGate -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "waivers[#$waiverIndex].gate" "waiver $waiverIndex is missing required field gate" "name the waived gate, for example W1"
        } elseif (-not (Test-WaiverGate $wGate)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.gate" "invalid gate name: $wGate" "use letters, digits, dot, colon, underscore, or hyphen (max 64)"
        }
        if ($wGate -ne "") {
            if (-not $seenWaivers.Add($wGate)) {
                Add-Diag "MANIFEST_FIELD" $manifestRel "$label.gate" "duplicate waiver gate: $wGate" "list each waived gate once"
            }
        }
        if ($wStatus -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.status" "missing required field status" 'set status to "waived"'
        } elseif ($wStatus -cne "waived") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.status" ('must be "waived", not "' + $wStatus + '" (a waiver is not a passed gate)') 'set status to "waived" or remove the gate from waivers'
        }
        if ($wReason -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.reason" "missing required field reason" "record why the gate was waived"
        }
        if ($wApprovedBy -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.approved_by" "missing required field approved_by" "record who approved the waiver"
        }
        if ($wApprovedAt -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.approved_at" "missing required field approved_at" "record the waiver approval timestamp"
        } elseif (-not (Test-UtcTimestamp $wApprovedAt)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.approved_at" "must be a real UTC timestamp YYYY-MM-DDTHH:MM:SSZ" "use an exact UTC timestamp"
        } elseif ($createdAt -ne "" -and (Test-UtcTimestamp $createdAt) -and (ConvertTo-Utc $wApprovedAt) -lt (ConvertTo-Utc $createdAt)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.approved_at" "must not precede created_at" "correct the waiver approval timestamp"
        }
        if ($wApprovedAt -ne "" -and (Test-UtcTimestamp $wApprovedAt) -and $approvedAt -ne "" -and (Test-UtcTimestamp $approvedAt) -and (ConvertTo-Utc $wApprovedAt) -gt (ConvertTo-Utc $approvedAt)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.approved_at" ("must not be later than manifest approved_at $approvedAt (a waiver approved after release approval cannot pass as a release-time waiver)") "approve the waiver at or before release approval, or record it against a later release"
        }
        if ($wDeferTo -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.defer_to" "missing required field defer_to" "name the later version that will verify the waived gate"
        } elseif (-not (Test-Semver $wDeferTo)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.defer_to" "must be a semantic version" "use MAJOR.MINOR.PATCH for the defer target"
        } elseif ($versionValue -ne "" -and (Test-Semver $versionValue) -and (Compare-Semver $wDeferTo $versionValue) -le 0) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.defer_to" "must be greater than version $versionValue (got $wDeferTo)" "defer the gate to a later release"
        }
        if ($wEvidenceRef -eq "") {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.evidence_ref" "missing required field evidence_ref" "record the waiver evidence location"
        } elseif (-not (Test-EvidenceRef $wEvidenceRef)) {
            Add-Diag "MANIFEST_FIELD" $manifestRel "$label.evidence_ref" "must reference waiver evidence (https URL, #123, owner/repo#123, or a relative .md path)" "record the decision record or comment that authorized the waiver"
        }
        $waiverCount++
        $waiverGates += $labelGate
        $waiverDefers += $(if ($wDeferTo -ne "") { $wDeferTo } else { "unknown" })
    }
}

function Write-Failure {
    foreach ($d in $script:diagList) { Write-Output $d }
    Write-Output ("FAILED|MANIFEST={0}|STATUS={1}|OWNERS={2}|ERRORS={3}" -f $manifestRel, $statusValue, $ownerCount, $script:diagCount)
    exit 1
}

if ($script:diagCount -gt 0) { Write-Failure }

if ($PrintBlock) {
    Write-Output "<!-- RELEASE-STATUS:START -->"
    Write-Output ("version: {0}" -f $versionValue)
    Write-Output ("tag: {0}" -f $tagValue)
    Write-Output ("commit: {0}" -f $commitValue)
    Write-Output ("status: {0}" -f $statusValue)
    Write-Output ("asset_size_bytes: {0}" -f $assetSizeValue)
    Write-Output ("asset_sha256: {0}" -f $assetShaValue)
    Write-Output "<!-- RELEASE-STATUS:END -->"
    exit 0
}

function Invoke-OwnerAudit {
    param([string]$Owner)

    $ownerPath = Join-Path $Root $Owner
    $parent = Split-Path -Parent $ownerPath
    if (Test-Path -LiteralPath $parent -PathType Container) {
        try {
            $resolvedParent = (Resolve-Path -LiteralPath $parent).ProviderPath
        } catch {
            Add-Diag "OWNER_FILE" $Owner "-" "cannot resolve owner directory" "fix the directory or the manifest path"
            return
        }
        $rootPrefix = $Root.TrimEnd([char[]]@([char]'/', [char]92)) + [System.IO.Path]::DirectorySeparatorChar
        $inside = $resolvedParent.Equals($Root, [System.StringComparison]::OrdinalIgnoreCase) -or $resolvedParent.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)
        if (-not $inside) {
            Add-Diag "OWNER_FILE" $Owner "-" "owner resolves outside the project root" "use a path inside the repository"
            return
        }
    }

    $item = Get-Item -LiteralPath $ownerPath -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) {
        Add-Diag "OWNER_FILE" $Owner "-" "status owner is missing or unreadable" "create the file or remove it from status_owners"
        return
    }
    if ($item.LinkType) {
        Add-Diag "OWNER_FILE" $Owner "-" "status owner must not be a symlink" "replace the symlink with a regular Markdown file"
        return
    }
    if ($item.PSIsContainer) {
        Add-Diag "OWNER_FILE" $Owner "-" "status owner is missing or unreadable" "create the file or remove it from status_owners"
        return
    }
    try {
        $lines = @(Get-Content -LiteralPath $ownerPath -ErrorAction Stop)
    } catch {
        Add-Diag "OWNER_FILE" $Owner "-" "status owner is missing or unreadable" "create the file or remove it from status_owners"
        return
    }

    $inBlock = $false
    $blocks = 0
    $startSeen = $false
    $endSeen = $false
    $block = @{}
    $seenField = @{}

    foreach ($line in $lines) {
        $t = ([string]$line).Trim()
        if ($t -eq '<!-- RELEASE-STATUS:START -->') {
            if ($inBlock) {
                Add-Diag "OWNER_FILE" $Owner "-" "nested RELEASE-STATUS:START marker" "keep exactly one closed block"
                continue
            }
            $inBlock = $true
            $blocks++
            $startSeen = $true
            continue
        }
        if ($t -eq '<!-- RELEASE-STATUS:END -->') {
            if (-not $inBlock) {
                Add-Diag "OWNER_FILE" $Owner "-" "RELEASE-STATUS:END without START" "keep exactly one closed block"
                $endSeen = $true
                continue
            }
            $inBlock = $false
            $endSeen = $true
            continue
        }
        if ($inBlock) {
            if ($t -eq "") { continue }
            $colon = $t.IndexOf(":")
            if ($colon -lt 1) {
                Add-Diag "OWNER_FIELD" $Owner "-" "malformed status line: $t" "use key: value"
                continue
            }
            $key = $t.Substring(0, $colon).Trim()
            $value = $t.Substring($colon + 1).Trim()
            if ($key -notin @("version", "tag", "commit", "status", "asset_size_bytes", "asset_sha256")) {
                Add-Diag "OWNER_FIELD" $Owner $key "unknown status field" "use only version, tag, commit, status, asset_size_bytes, asset_sha256"
                continue
            }
            if ($seenField.ContainsKey($key)) {
                Add-Diag "OWNER_FIELD" $Owner $key "duplicate status field" "keep one line per field"
                continue
            }
            $seenField[$key] = $true
            $block[$key] = $value
        }
    }

    if ($inBlock) {
        Add-Diag "OWNER_FILE" $Owner "-" "RELEASE-STATUS:START without END" "close the managed block"
        return
    }
    if ($blocks -eq 0) {
        Add-Diag "OWNER_FILE" $Owner "-" "missing RELEASE-STATUS block" "generate the block with -PrintBlock and paste it into the file"
        return
    }
    if ($blocks -gt 1) {
        Add-Diag "OWNER_FILE" $Owner "-" "duplicate RELEASE-STATUS blocks" "keep exactly one managed block"
        return
    }
    if (-not $startSeen -or -not $endSeen) {
        Add-Diag "OWNER_FILE" $Owner "-" "incomplete RELEASE-STATUS markers" "keep one START/END pair"
        return
    }

    $expectedPairs = @(
        @("version", $versionValue),
        @("tag", $tagValue),
        @("commit", $commitValue),
        @("status", $statusValue),
        @("asset_size_bytes", $assetSizeValue),
        @("asset_sha256", $assetShaValue)
    )
    foreach ($pair in $expectedPairs) {
        $key = [string]$pair[0]
        $expected = [string]$pair[1]
        if (-not $seenField.ContainsKey($key)) {
            Add-Diag "OWNER_FIELD" $Owner $key "missing status field" "add $key with the manifest value"
            continue
        }
        if ([string]$block[$key] -ne $expected) {
            Add-Diag "OWNER_FIELD" $Owner $key ("stale value: expected '{0}', found '{1}'" -f $expected, [string]$block[$key]) "regenerate the block with -PrintBlock"
        }
    }

    Invoke-VisibleStatusAudit -Owner $Owner -OwnerPath $ownerPath
}

function ConvertTo-StatusLabel {
    param([string]$Text)
    $s = $Text -replace '^[\s#>\*-]*', ''
    $s = $s -replace '^(\*\*|__|\*|_)', ''
    return $s
}
function Test-StatusLabelMatch {
    param([string]$Stripped)
    return ($Stripped -cmatch '^(Current release|Shipped|Status)(\*\*|__|\*|_)?\s*:')
}
function Test-StatusProjectingFile {
    param([string]$Rel)
    $path = Join-Path $Root $Rel
    $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item -or $item.PSIsContainer -or $item.LinkType) { return $false }
    try {
        foreach ($line in [System.IO.File]::ReadLines($path)) {
            $t = ([string]$line).Trim()
            if ($t.Contains('RELEASE-STATUS:START')) { return $true }
            $stripped = ConvertTo-StatusLabel $t
            if (Test-StatusLabelMatch $stripped) { return $true }
        }
    } catch { return $false }
    return $false
}

function Invoke-VisibleStatusAudit {
    param([string]$Owner, [string]$OwnerPath)
    if ([string]::IsNullOrEmpty($versionValue)) { return }
    # Release-lifecycle gate: a candidate/approved/tagged manifest projects an
    # in-flight version while owners still name the last published release, so
    # visible lines are only enforced once the manifest is published.
    if ($statusValue -ne 'published') { return }
    try {
        $lines = @([System.IO.File]::ReadAllLines($OwnerPath))
    } catch { return }
    $inBlock = $false
    foreach ($rawLine in $lines) {
        $t = ([string]$rawLine).Trim()
        if ($t -eq '<!-- RELEASE-STATUS:START -->') { $inBlock = $true; continue }
        if ($t -eq '<!-- RELEASE-STATUS:END -->') { $inBlock = $false; continue }
        if ($inBlock) { continue }
        $stripped = ConvertTo-StatusLabel $t
        if (-not (Test-StatusLabelMatch $stripped)) { continue }
        $m = [regex]::Matches($stripped, '[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?')
        if ($m.Count -gt 0) {
            foreach ($hit in $m) {
                if ($hit.Value -ne $versionValue) {
                    Add-Diag "OWNER_FIELD" $Owner "visible-status" ("stale visible status line: '{0}' names {1}, manifest version is {2}" -f $t, $hit.Value, $versionValue) "update the visible Current release/Shipped/Status line to $versionValue"
                    break
                }
            }
        }
        $lower = $stripped.ToLowerInvariant()
        if ($lower.Contains('not yet published') -or $lower.Contains('not published') -or $lower.Contains('unpublished')) {
            Add-Diag "OWNER_FIELD" $Owner "visible-status" ("stale visible status line: '{0}' claims unpublished, manifest status is published" -f $t) "update the visible status line to the published release"
        }
    }
}

function Invoke-MandatorySurfaceAudit {
    $registeredSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($o in $owners) { [void]$registeredSet.Add([string]$o) }
    $coreCandidates = @('README.md', 'docs/STATE.md')
    if (-not [string]::IsNullOrEmpty($versionValue)) {
        $coreCandidates += ('docs/releases/{0}.md' -f $versionValue)
        $coreCandidates += ('docs/releases/v{0}.md' -f $versionValue)
    }
    foreach ($cand in $coreCandidates) {
        $p = Join-Path $Root $cand
        $item = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        if ($null -eq $item -or $item.PSIsContainer -or $item.LinkType) { continue }
        if ($registeredSet.Contains($cand)) { continue }
        Add-Diag "OWNER_MISSING" $cand "-" "mandatory current-status surface exists but is not listed in status_owners" ("add {0} to status_owners with a matching RELEASE-STATUS block" -f $cand)
    }
    foreach ($cand in @('CHECKLIST.md', 'docs/CHECKLIST.md', 'docs/README.md', 'docs/index.md', 'PROMPTKIT.md')) {
        if ($registeredSet.Contains($cand)) { continue }
        $p = Join-Path $Root $cand
        $item = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        if ($null -eq $item -or $item.PSIsContainer -or $item.LinkType) { continue }
        if (Test-StatusProjectingFile -Rel $cand) {
            Add-Diag "OWNER_MISSING" $cand "-" "status-projecting surface exists but is not listed in status_owners" ("add {0} to status_owners with a matching RELEASE-STATUS block" -f $cand)
        }
    }
}

function Invoke-UnregisteredOwnerScan {
    $skipDirs = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]@(".git", "node_modules", ".promptkit", "vendor", "dist", "build"),
        [System.StringComparer]::Ordinal
    )
    $registered = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($o in $owners) {
        [void]$registered.Add([string]$o)
    }

    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@([char]'/', [char]92))
    $rootPrefix = $rootFull + [System.IO.Path]::DirectorySeparatorChar
    $unregistered = New-Object System.Collections.Generic.List[string]

    $queue = New-Object System.Collections.Generic.Queue[object]
    $queue.Enqueue([pscustomobject]@{
        Dir = [System.IO.DirectoryInfo]::new($rootFull)
        Rel = ""
    })

    while ($queue.Count -gt 0) {
        $entry = $queue.Dequeue()
        $dirInfo = $entry.Dir
        $dirRel = [string]$entry.Rel

        try {
            $subDirs = $dirInfo.EnumerateDirectories()
        } catch {
            continue
        }
        foreach ($subDir in $subDirs) {
            if ($skipDirs.Contains($subDir.Name)) { continue }
            if ($subDir.LinkType -or (($subDir.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) { continue }
            $subFull = [System.IO.Path]::GetFullPath($subDir.FullName)
            if (-not $subFull.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            $subRel = if ($dirRel -eq "") { $subDir.Name } else { "$dirRel/$($subDir.Name)" }
            $queue.Enqueue([pscustomobject]@{
                Dir = $subDir
                Rel = $subRel
            })
        }

        try {
            $files = $dirInfo.EnumerateFiles()
        } catch {
            continue
        }
        foreach ($file in $files) {
            if (-not $file.Name.EndsWith(".md", [System.StringComparison]::Ordinal)) { continue }
            if ($file.LinkType -or (($file.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) { continue }
            $fileFull = [System.IO.Path]::GetFullPath($file.FullName)
            if (-not $fileFull.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            $fileRel = if ($dirRel -eq "") { $file.Name } else { "$dirRel/$($file.Name)" }
            if ($registered.Contains($fileRel)) { continue }

            try {
                foreach ($line in [System.IO.File]::ReadLines($fileFull)) {
                    if (([string]$line).Trim() -eq '<!-- RELEASE-STATUS:START -->') {
                        $unregistered.Add($fileRel)
                        break
                    }
                }
            } catch {
                continue
            }
        }
    }

    $unregistered.Sort([System.StringComparer]::Ordinal)
    foreach ($relPath in $unregistered) {
        Add-Diag "OWNER_UNREGISTERED" $relPath "-" "file contains RELEASE-STATUS:START block but is not listed in status_owners" ("add {0} to status_owners or remove the managed block" -f $relPath)
    }
}

Invoke-MandatorySurfaceAudit

foreach ($owner in $owners) {
    Invoke-OwnerAudit -Owner $owner
}
Invoke-UnregisteredOwnerScan

if ($script:diagCount -gt 0) { Write-Failure }

if ($waiverCount -gt 0) {
    Write-Output ("VALID|MANIFEST={0}|STATUS={1}|OWNERS={2}|WAIVERS={3}|WAIVED_GATES={4}|DEFERRED_TO={5}" -f $manifestRel, $statusValue, $ownerCount, $waiverCount, ($waiverGates -join ','), ($waiverDefers -join ','))
} else {
    Write-Output ("VALID|MANIFEST={0}|STATUS={1}|OWNERS={2}" -f $manifestRel, $statusValue, $ownerCount)
}
exit 0
