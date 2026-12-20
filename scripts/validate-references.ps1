# Validation Script: Verify workflow/template/protocol references, reader-facing
# markdown links and anchors, and script links (PowerShell twin).
# Run from repository root: .\.promptkit\scripts\validate-references.ps1
#
# Parsing notes and documented limitations (mirrors validate-references.sh):
# - Markdown structure is parsed deterministically line by line; headings and
#   explicit HTML anchors are indexed lazily once per resolved Markdown target
#   on its first fragment lookup, then cached for the rest of the run. Backtick
#   and tilde fences (3+ markers, up to 3 leading spaces) and HTML comments are
#   excluded. Comment delimiters inside complete same-line inline code spans do
#   not start or end comment state. Same-line inline code spans (matching
#   backtick run lengths) are excluded from generic link and HTML-anchor
#   parsing; concrete .promptkit/{workflows,templates,protocols}/...md and
#   relative templates/...md reference checks still run inside inline code.
#   Cross-line inline code spans are not special-cased.
# - ATX headings (# through ######) use GitHub-style slugs: lowercase, keep
#   Unicode letters/numbers, underscore, hyphen and spaces, turn spaces into
#   hyphens, strip paired underscore emphasis delimiters while preserving
#   literal underscores in identifiers such as foo_bar and all content inside
#   inline code spans throughout heading cleanup, decode basic HTML entities,
#   and allocate collision suffixes -1, -2, ... against already emitted
#   heading slugs in the same file. Setext headings and Markdown
#   reference-style links are not parsed. Unicode handling is deterministic
#   and independent of the host locale (UTF-8 decoding and full .NET Unicode
#   categories/case folding); the Bash twin fails explicitly on codepoints
#   outside its documented bounded Unicode set when a required fragment
#   target cannot resolve, instead of guessing.
# - Explicit HTML id/name anchors are indexed exactly (case-sensitive).
#   Heading-slug and explicit-anchor fragments are matched case-sensitively
#   after percent-decoding; percent-decoding applies to fragments only.
# - Link targets checked for existence are relative local markdown links ending
#   in .md/.sh/.ps1/.mjs (plus in-page #fragments). External, root-absolute,
#   Windows-drive, placeholder (<{ $), and other-extension links are skipped.
#   Fragments on non-.md targets (for example .sh#L10) are ignored after the
#   file exists. Path existence uses host filesystem case behavior.
# - Existing historical source-directory link exemptions remain: docs/releases/,
#   docs/tasks/, docs/archive/, docs/internal/, docs/spikes/. Active sources
#   linking into historical targets are still checked, including anchors.
# - Trailing .promptkit/{templates,workflows,protocols}/ references and relative
#   templates/ references are checked on comment/fence-filtered lines with
#   inline code included for concrete references (generic Markdown links stay
#   excluded inside inline code). Trigger scanning (pk: tokens) preserves the
#   existing inline-code behavior and excludes docs/specs/ only.

param(
    [string]$PromptKitDir = ".promptkit",
    [switch]$Strict
)

$ErrorActionPreference = "Continue"
$script:ErrorCount = 0
$script:WarningCount = 0

Write-Host "`n🔍 PromptKit OS Reference Validation`n" -ForegroundColor Cyan

# Resolve paths
if (-not (Test-Path $PromptKitDir)) {
    Write-Host "❌ ERROR: PromptKit directory not found: $PromptKitDir" -ForegroundColor Red
    exit 1
}

$script:PromptKitRoot = (Resolve-Path $PromptKitDir).Path.TrimEnd('\', '/')

# Define directories to scan
$WorkflowsDir = Join-Path $script:PromptKitRoot "workflows"
$ProtocolsDir = Join-Path $script:PromptKitRoot "protocols"
$TemplatesDir = Join-Path $script:PromptKitRoot "templates"
$ActivitiesDir = Join-Path $script:PromptKitRoot "activities"
$DocsDir = Join-Path $script:PromptKitRoot "docs"
$ExamplesDir = Join-Path $script:PromptKitRoot "examples"
$NotesDir = Join-Path $script:PromptKitRoot "notes"

Write-Host "📂 Scanning directories:" -ForegroundColor Yellow
Write-Host "   - $WorkflowsDir"
Write-Host "   - $ProtocolsDir"
Write-Host "   - $TemplatesDir"
Write-Host "   - $ActivitiesDir"
Write-Host "   - $DocsDir"
Write-Host "   - $ExamplesDir"
Write-Host "   - $NotesDir"
Write-Host "   - $script:PromptKitRoot (top level)`n"

function Convert-ToRelPath {
    param([string]$FullName)
    $rel = $FullName.Substring($script:PromptKitRoot.Length).TrimStart('\', '/')
    return $rel.Replace('\', '/')
}

function Sort-Ordinal {
    param([System.Collections.Generic.List[string]]$Items)
    $arr = $Items.ToArray()
    if ($arr.Length -gt 1) {
        [Array]::Sort($arr, [System.StringComparer]::Ordinal)
    }
    return $arr
}

# Deterministic source file list.
$allMdSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($dir in @($WorkflowsDir, $ProtocolsDir, $TemplatesDir, $ActivitiesDir, $DocsDir, $ExamplesDir, $NotesDir)) {
    if (-not (Test-Path $dir)) { continue }
    foreach ($file in @(Get-ChildItem -Path $dir -Filter "*.md" -Recurse -File -ErrorAction SilentlyContinue)) {
        [void]$allMdSet.Add((Convert-ToRelPath $file.FullName))
    }
}
foreach ($file in @(Get-ChildItem -Path (Join-Path $script:PromptKitRoot "*.md") -File -ErrorAction SilentlyContinue)) {
    [void]$allMdSet.Add((Convert-ToRelPath $file.FullName))
}
$allMdList = [System.Collections.Generic.List[string]]::new()
foreach ($item in $allMdSet) { [void]$allMdList.Add($item) }
$AllMarkdownRel = @(Sort-Ordinal $allMdList)

Write-Host "📄 Found $($AllMarkdownRel.Count) markdown files to validate`n" -ForegroundColor Cyan

# Anti-typo check for setup script commands. Scope parity with the Bash twin:
# scan every file under the root (not only *.md), excluding VCS/worktree internals.
# Compute the root-relative path inline so a repository root below an ancestor
# .worktrees directory is still scanned; exclude only exact components,
# case-insensitively to preserve prior PowerShell -notmatch semantics.
Write-Host "🔍 Checking for setup script typos..." -ForegroundColor Cyan
$typoPattern = 'i' + ' nit\.ps1'
$typoExcludePattern = [regex]::new('(^|/)(\.git|\.worktrees|node_modules)(/|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
$typoRootLength = $script:PromptKitRoot.Length
$typoFiles = Get-ChildItem -Path $script:PromptKitRoot -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object {
        $relPath = $_.FullName.Substring($typoRootLength).TrimStart('\', '/').Replace('\', '/')
        -not $typoExcludePattern.IsMatch($relPath)
    } |
    Select-String -Pattern $typoPattern
if ($typoFiles) {
    Write-Host "  ❌ BROKEN: Setup typo found in repository:" -ForegroundColor Red
    $typoFiles | ForEach-Object { Write-Host "     $($_.Path):$($_.LineNumber)" -ForegroundColor Red }
    $script:ErrorCount++
} else {
    Write-Host "  ✅ No setup script typos found" -ForegroundColor Green
}
Write-Host ""

# Historical source exemptions. Only the generic markdown-link check is
# exempted for these source directories; targets remain indexed/validated and
# active sources linking into them are checked. No blanket validator bypass.
$script:LinkExemptDirs = @("docs/releases/", "docs/tasks/", "docs/archive/", "docs/internal/", "docs/spikes/")
$script:TriggerScanExemptDirs = @("docs/specs/")

function Test-LinkExempt {
    param([string]$RelPath)
    $normalized = $RelPath.Replace('\', '/')
    foreach ($exempt in $script:LinkExemptDirs) {
        if ($normalized.StartsWith($exempt, [System.StringComparison]::Ordinal)) { return $true }
    }
    return $false
}

function Test-TriggerScanExempt {
    param([string]$RelPath)
    $normalized = $RelPath.Replace('\', '/')
    foreach ($exempt in $script:TriggerScanExemptDirs) {
        if ($normalized.StartsWith($exempt, [System.StringComparison]::Ordinal)) { return $true }
    }
    return $false
}

# --- Markdown structure helpers -------------------------------------------

function Get-FenceOpen {
    param([string]$Line)
    $n = $Line.Length
    $spaces = 0
    while ($spaces -lt $n -and $Line[$spaces] -eq [char]32) { $spaces++ }
    if ($spaces -gt 3 -or $spaces -ge $n) { return $null }
    $ch = $Line[$spaces]
    if ($ch -ne [char]'`' -and $ch -ne [char]'~') { return $null }
    $run = 0
    while (($spaces + $run) -lt $n -and $Line[$spaces + $run] -eq $ch) { $run++ }
    if ($run -lt 3) { return $null }
    if ($ch -eq [char]'`') {
        $rest = $Line.Substring($spaces + $run)
        if ($rest.Contains('`')) { return $null }
    }
    return @{ Char = [string]$ch; Len = $run }
}

function Test-FenceCloseLine {
    param([string]$Line, [string]$Char, [int]$MinLen)
    $n = $Line.Length
    $spaces = 0
    while ($spaces -lt $n -and $Line[$spaces] -eq [char]32) { $spaces++ }
    if ($spaces -gt 3) { return $false }
    $run = 0
    $target = [char]$Char
    while (($spaces + $run) -lt $n -and $Line[$spaces + $run] -eq $target) { $run++ }
    if ($run -lt $MinLen) { return $false }
    $tail = $Line.Substring($spaces + $run)
    return ($tail -match '^[ \t]*$')
}

function Remove-Comments {
    param([string]$Text, [ref]$InComment)
    $sb = [System.Text.StringBuilder]::new()
    $i = 0
    $n = $Text.Length
    while ($i -lt $n) {
        if ($InComment.Value) {
            $idx = $Text.IndexOf('-->', $i, [System.StringComparison]::Ordinal)
            if ($idx -lt 0) { break }
            $i = $idx + 3
            $InComment.Value = $false
            continue
        }
        $c = $Text[$i]
        if ($c -eq [char]'`') {
            $k = $i
            while ($k -lt $n -and $Text[$k] -eq [char]'`') { $k++ }
            $run = $k - $i
            $j = $k
            $found = -1
            while ($j -lt $n) {
                $next = $Text.IndexOf([char]'`', $j)
                if ($next -lt 0) { break }
                $m = $next
                while ($m -lt $n -and $Text[$m] -eq [char]'`') { $m++ }
                if (($m - $next) -eq $run) { $found = $m; break }
                $j = $m
            }
            if ($found -ge 0) {
                [void]$sb.Append($Text.Substring($i, $found - $i))
                $i = $found
            } else {
                [void]$sb.Append($Text.Substring($i, $run))
                $i = $k
            }
            continue
        }
        if (($i + 4) -le $n -and $Text.Substring($i, 4) -eq '<!--') {
            $InComment.Value = $true
            $i += 4
            continue
        }
        [void]$sb.Append($c)
        $i++
    }
    return $sb.ToString()
}

function Remove-InlineCode {
    param([string]$Text, [bool]$KeepContent)
    if (-not $Text.Contains('`')) { return $Text }
    $sb = [System.Text.StringBuilder]::new()
    $i = 0
    $n = $Text.Length
    while ($i -lt $n) {
        $bt = $Text.IndexOf([char]'`', $i)
        if ($bt -lt 0) {
            [void]$sb.Append($Text.Substring($i))
            break
        }
        if ($bt -gt $i) { [void]$sb.Append($Text.Substring($i, $bt - $i)) }
        $run = 1
        while (($bt + $run) -lt $n -and $Text[$bt + $run] -eq [char]'`') { $run++ }
        $j = $bt + $run
        $found = -1
        $end = -1
        while ($j -lt $n) {
            $next = $Text.IndexOf([char]'`', $j)
            if ($next -lt 0) { break }
            $r = 1
            while (($next + $r) -lt $n -and $Text[$next + $r] -eq [char]'`') { $r++ }
            if ($r -eq $run) {
                $found = $next
                $end = $next + $r
                break
            }
            $j = $next + $r
        }
        if ($found -ge 0) {
            if ($KeepContent) {
                [void]$sb.Append($Text.Substring($bt + $run, $found - ($bt + $run)))
            }
            $i = $end
        } else {
            [void]$sb.Append($Text.Substring($bt, $run))
            $i = $bt + $run
        }
    }
    return $sb.ToString()
}

function Protect-CodeSpans {
    param([string]$Text, [System.Collections.Generic.List[string]]$Spans)
    if (-not $Text.Contains('`')) { return $Text }
    $sb = [System.Text.StringBuilder]::new()
    $i = 0
    $n = $Text.Length
    while ($i -lt $n) {
        $bt = $Text.IndexOf([char]'`', $i)
        if ($bt -lt 0) {
            [void]$sb.Append($Text.Substring($i))
            break
        }
        if ($bt -gt $i) { [void]$sb.Append($Text.Substring($i, $bt - $i)) }
        $run = 1
        while (($bt + $run) -lt $n -and $Text[$bt + $run] -eq [char]'`') { $run++ }
        $j = $bt + $run
        $found = -1
        $end = -1
        while ($j -lt $n) {
            $next = $Text.IndexOf([char]'`', $j)
            if ($next -lt 0) { break }
            $r = 1
            while (($next + $r) -lt $n -and $Text[$next + $r] -eq [char]'`') { $r++ }
            if ($r -eq $run) {
                $found = $next
                $end = $next + $r
                break
            }
            $j = $next + $r
        }
        if ($found -ge 0) {
            $Spans.Add($Text.Substring($bt + $run, $found - ($bt + $run))) | Out-Null
            [void]$sb.Append([char]1).Append([string]($Spans.Count - 1)).Append([char]2)
            $i = $end
        } else {
            [void]$sb.Append($Text.Substring($bt, $run))
            $i = $bt + $run
        }
    }
    return $sb.ToString()
}

function Restore-CodeSpans {
    param([string]$Text, [System.Collections.Generic.List[string]]$Spans)
    if ($Spans.Count -eq 0) { return $Text }
    $sb = [System.Text.StringBuilder]::new()
    $i = 0
    $n = $Text.Length
    while ($i -lt $n) {
        if ($Text[$i] -eq [char]1) {
            $i++
            $num = ''
            while ($i -lt $n -and $Text[$i] -ne [char]2) {
                $num += $Text[$i]
                $i++
            }
            if ($i -lt $n) { $i++ }
            $idx = 0
            if ([int]::TryParse($num, [ref]$idx) -and $idx -ge 0 -and $idx -lt $Spans.Count) {
                [void]$sb.Append($Spans[$idx])
            }
        } else {
            [void]$sb.Append($Text[$i])
            $i++
        }
    }
    return $sb.ToString()
}

function Get-AtxHeadingText {
    param([string]$Line)
    $n = $Line.Length
    $spaces = 0
    while ($spaces -lt $n -and $Line[$spaces] -eq [char]32) { $spaces++ }
    if ($spaces -gt 3) { return $null }
    $i = $spaces
    $hashes = 0
    while (($i + $hashes) -lt $n -and $hashes -lt 7 -and $Line[$i + $hashes] -eq [char]'#') { $hashes++ }
    if ($hashes -lt 1 -or $hashes -gt 6) { return $null }
    $pos = $i + $hashes
    if ($pos -lt $n) {
        $c = $Line[$pos]
        if ($c -ne [char]32 -and $c -ne [char]9) { return $null }
    }
    $rest = $Line.Substring($pos).Trim(" `t".ToCharArray())
    if ($rest -match '#+$') {
        $m = [regex]::Match($rest, '#+$')
        $prefix = $rest.Substring(0, $rest.Length - $m.Value.Length)
        if ($prefix.Length -eq 0 -or $prefix.EndsWith(' ') -or $prefix.EndsWith("`t")) {
            $rest = $prefix.TrimEnd(" `t".ToCharArray())
        }
    }
    return $rest
}

function Test-AsciiWhitespace {
    param([char]$Ch)
    $code = [int]$Ch
    return ($code -eq 32 -or $code -eq 9 -or $code -eq 10 -or $code -eq 13)
}

function Test-AsciiEmphasisBoundary {
    param([char]$Ch)
    if (Test-AsciiWhitespace $Ch) { return $true }
    $code = [int]$Ch
    if ($code -eq 95) { return $false }
    if ($code -eq 1 -or $code -eq 2) { return $true }
    return (($code -ge 33 -and $code -le 47) -or ($code -ge 58 -and $code -le 64) -or ($code -ge 91 -and $code -le 96) -or ($code -ge 123 -and $code -le 126))
}

function Remove-Emphasis {
    param([string]$Text)
    if (-not $Text.Contains('_')) { return $Text }
    $sb = [System.Text.StringBuilder]::new()
    $i = 0
    $n = $Text.Length
    while ($i -lt $n) {
        if ($Text[$i] -eq [char]'_') {
            $j = $i
            while ($j -lt $n -and $Text[$j] -eq [char]'_') { $j++ }
            $run = $j - $i
            $prevBoundary = ($i -eq 0) -or (Test-AsciiEmphasisBoundary $Text[$i - 1])
            $nextOk = ($j -lt $n) -and (-not (Test-AsciiWhitespace $Text[$j])) -and ($Text[$j] -ne [char]'_')
            if (($run -le 3) -and $prevBoundary -and $nextOk) {
                $k = $j
                $found = -1
                while ($k -lt $n) {
                    if ($Text[$k] -eq [char]'_') {
                        $m = $k
                        while ($m -lt $n -and $Text[$m] -eq [char]'_') { $m++ }
                        if (($m - $k) -eq $run) {
                            $prevOk = ($k -gt 0) -and (-not (Test-AsciiWhitespace $Text[$k - 1])) -and ($Text[$k - 1] -ne [char]'_')
                            $nextBoundary = ($m -ge $n) -or (Test-AsciiEmphasisBoundary $Text[$m])
                            if ($prevOk -and $nextBoundary) { $found = $k; break }
                        }
                        $k = $m
                    } else {
                        $k++
                    }
                }
                if ($found -ge 0) {
                    $inner = $Text.Substring($j, $found - $j)
                    [void]$sb.Append((Remove-Emphasis $inner))
                    $i = $found + $run
                    continue
                }
            }
            [void]$sb.Append($Text.Substring($i, $run))
            $i = $j
            continue
        }
        [void]$sb.Append($Text[$i])
        $i++
    }
    return $sb.ToString()
}

function Clean-HeadingText {
    param([string]$Text)
    $spans = [System.Collections.Generic.List[string]]::new()
    $s = Protect-CodeSpans $Text $spans
    $s = [regex]::Replace($s, '!?\[([^\]]*)\]\([^)]*\)', '$1')
    $s = [regex]::Replace($s, '<[^>]*>', '')
    $s = $s.Replace('&amp;', '&').Replace('&lt;', '<').Replace('&gt;', '>').Replace('&quot;', '"').Replace('&#39;', "'")
    $s = Remove-Emphasis $s
    $s = Restore-CodeSpans $s $spans
    return $s.Trim(" `t".ToCharArray())
}

function ConvertTo-Slug {
    param([string]$Text)
    $s = $Text.ToLowerInvariant()
    $s = [regex]::Replace($s, '[^\p{L}\p{N}\p{Pc}\- ]', '')
    $s = $s.Replace(' ', '-')
    return $s
}

function Convert-PercentDecoded {
    param([string]$Text)
    if (-not $Text.Contains('%')) { return $Text }
    $bytes = [System.Collections.Generic.List[byte]]::new()
    $i = 0
    while ($i -lt $Text.Length) {
        if ($Text[$i] -eq [char]'%' -and ($i + 2) -lt $Text.Length -and [System.Uri]::IsHexDigit($Text[$i + 1]) -and [System.Uri]::IsHexDigit($Text[$i + 2])) {
            $hex = $Text.Substring($i + 1, 2)
            $bytes.Add([Convert]::ToByte($hex, 16))
            $i += 3
            continue
        }
        $ch = $Text[$i]
        if ([char]::IsHighSurrogate($ch) -and ($i + 1) -lt $Text.Length -and [char]::IsLowSurrogate($Text[$i + 1])) {
            $part = $Text.Substring($i, 2)
            $i += 2
            foreach ($b in [System.Text.Encoding]::UTF8.GetBytes($part)) { $bytes.Add($b) }
        } else {
            $i++
            foreach ($b in [System.Text.Encoding]::UTF8.GetBytes([string]$ch)) { $bytes.Add($b) }
        }
    }
    return [System.Text.Encoding]::UTF8.GetString($bytes.ToArray())
}

function Resolve-RelPath {
    param([string]$BaseDir, [string]$Path)
    $combined = if ([string]::IsNullOrEmpty($BaseDir) -or $BaseDir -eq '.') { $Path } else { "$BaseDir/$Path" }
    $stack = [System.Collections.Generic.List[string]]::new()
    foreach ($seg in ($combined -split '/')) {
        if ($seg -eq '' -or $seg -eq '.') { continue }
        if ($seg -eq '..') {
            if ($stack.Count -gt 0 -and $stack[$stack.Count - 1] -ne '..') {
                $stack.RemoveAt($stack.Count - 1)
            } else {
                $stack.Add('..')
            }
        } else {
            $stack.Add($seg)
        }
    }
    return [string]::Join('/', $stack)
}

function Get-DirName {
    param([string]$RelPath)
    $idx = $RelPath.LastIndexOf('/')
    if ($idx -lt 1) { return '.' }
    return $RelPath.Substring(0, $idx)
}

function Get-RootTargetExists {
    param([string]$RelPath)
    if ([string]::IsNullOrEmpty($RelPath)) { return $false }
    if ($RelPath.StartsWith('/', [System.StringComparison]::Ordinal)) { return $false }
    if ($RelPath -eq '..' -or $RelPath.StartsWith('../', [System.StringComparison]::Ordinal)) { return $false }
    $sep = [System.IO.Path]::DirectorySeparatorChar
    $candidate = [System.IO.Path]::Combine($script:PromptKitRoot, $RelPath.Replace('/', $sep))
    return (Test-Path -LiteralPath $candidate -PathType Leaf)
}

function Get-MarkdownLinks {
    param([string]$Line)
    $results = [System.Collections.Generic.List[object]]::new()
    $n = $Line.Length
    $pos = 0
    while ($pos -lt $n) {
        $idx = $Line.IndexOf('](', $pos, [System.StringComparison]::Ordinal)
        if ($idx -lt 0) { break }
        $start = $idx + 2
        $q = $start
        while ($q -lt $n -and ($Line[$q] -eq [char]32 -or $Line[$q] -eq [char]9)) { $q++ }
        if ($q -ge $n) { break }
        $raw = ''
        $endpos = -1
        if ($Line[$q] -eq [char]'<') {
            $gt = $Line.IndexOf([char]'>', $q + 1)
            if ($gt -lt 0) { $pos = $idx + 2; continue }
            $raw = $Line.Substring($q + 1, $gt - $q - 1)
            $j = $gt + 1
            $esc = $false
            $found = $false
            while ($j -lt $n) {
                $c = $Line[$j]
                if ($esc) { $esc = $false; $j++; continue }
                if ($c -eq [char]'\') { $esc = $true; $j++; continue }
                if ($c -eq [char]')') { $found = $true; break }
                $j++
            }
            if (-not $found) { $pos = $idx + 2; continue }
            $endpos = $j
        } else {
            $j = $q
            $depth = 1
            $esc = $false
            $found = $false
            while ($j -lt $n) {
                $c = $Line[$j]
                if ($esc) { $esc = $false; $j++; continue }
                if ($c -eq [char]'\') { $esc = $true; $j++; continue }
                if ($c -eq [char]'(') { $depth++ }
                elseif ($c -eq [char]')') {
                    $depth--
                    if ($depth -eq 0) { $found = $true; break }
                }
                $j++
            }
            if (-not $found) { $pos = $idx + 2; continue }
            $endpos = $j
            $content = $Line.Substring($q, $j - $q)
            $sb = [System.Text.StringBuilder]::new()
            $esc2 = $false
            for ($k = 0; $k -lt $content.Length; $k++) {
                $c = $content[$k]
                if ($esc2) { [void]$sb.Append($c); $esc2 = $false; continue }
                if ($c -eq [char]'\') { $esc2 = $true; continue }
                if ($c -eq [char]32 -or $c -eq [char]9) { break }
                [void]$sb.Append($c)
            }
            $raw = $sb.ToString()
        }
        $pos = $endpos + 1
        if ([string]::IsNullOrEmpty($raw)) { continue }
        if ([regex]::IsMatch($raw, '^[A-Za-z][A-Za-z0-9+.-]*:')) { continue }
        if ($raw.StartsWith('/', [System.StringComparison]::Ordinal)) { continue }
        if ($raw.Contains('<') -or $raw.Contains('{') -or $raw.Contains('$') -or $raw.Contains('>')) { continue }
        $hasFrag = $false
        $frag = ''
        $pathPart = $raw
        if ($raw.StartsWith('#', [System.StringComparison]::Ordinal)) {
            $pathPart = ''
            $hasFrag = $true
            $frag = $raw.Substring(1)
        } else {
            $hidx = $raw.IndexOf('#')
            if ($hidx -ge 0) {
                $pathPart = $raw.Substring(0, $hidx)
                $frag = $raw.Substring($hidx + 1)
                $hasFrag = $true
            }
        }
        if ($pathPart.Length -gt 0) {
            $lower = $pathPart.ToLowerInvariant()
            $supported = $lower.EndsWith('.md', [System.StringComparison]::Ordinal) -or
                         $lower.EndsWith('.sh', [System.StringComparison]::Ordinal) -or
                         $lower.EndsWith('.ps1', [System.StringComparison]::Ordinal) -or
                         $lower.EndsWith('.mjs', [System.StringComparison]::Ordinal)
            if (-not $supported) { continue }
        }
        $results.Add([pscustomobject]@{
            Raw = $raw
            PathPart = $pathPart
            Fragment = $frag
            HasFragment = $hasFrag
        })
    }
    return $results
}

# --- Lazy cached heading / explicit-anchor index ---------------------------
# Each resolved Markdown target is parsed once on its first fragment lookup and
# cached for later lookups. Historical targets linked from active docs are
# therefore still parsed on demand.

$AnchorIndex = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]::new([System.StringComparer]::Ordinal)
$headingTest = [regex]::new('^ {0,3}#{1,6}([ \t]|$)')
$fenceStartPattern = [regex]::new('^ {0,3}[`~]')
$tagPattern = [regex]::new('<[A-Za-z][^>]*>')
$attrPattern = [regex]::new('(?i)(?:^|\s)(id|name)\s*=\s*(?:"([^"]*)"|''([^'']*)''|([^\s"''=<>`]+))')

function Initialize-TargetAnchorIndex {
    param([string]$TargetRel)
    if ($script:AnchorIndex.ContainsKey($TargetRel)) { return }
    $anchorSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    [void]$script:AnchorIndex.Add($TargetRel, $anchorSet)
    $headingSlugs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $full = Join-Path $script:PromptKitRoot ($TargetRel.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
    $lines = [System.IO.File]::ReadAllLines($full)
    $inFence = $false
    $fenceChar = ''
    $fenceLen = 0
    $inComment = $false

    for ($ln = 0; $ln -lt $lines.Length; $ln++) {
        $raw = $lines[$ln]
        if ($inFence) {
            if (Test-FenceCloseLine $raw $fenceChar $fenceLen) {
                $inFence = $false; $fenceChar = ''; $fenceLen = 0
            }
            continue
        }
        if (-not $inComment -and $fenceStartPattern.IsMatch($raw)) {
            $fo = Get-FenceOpen $raw
            if ($null -ne $fo) {
                $inFence = $true; $fenceChar = $fo.Char; $fenceLen = $fo.Len
                continue
            }
        }
        if ($inComment -or $raw.Contains('<!--')) {
            $commentState = $inComment
            $line = Remove-Comments $raw ([ref]$commentState)
            $inComment = $commentState
        } else {
            $line = $raw
        }
        if ([string]::IsNullOrEmpty($line)) { continue }
        if (-not $inComment -and $fenceStartPattern.IsMatch($line)) {
            $fo = Get-FenceOpen $line
            if ($null -ne $fo) {
                $inFence = $true; $fenceChar = $fo.Char; $fenceLen = $fo.Len
                continue
            }
        }

        if ($headingTest.IsMatch($line)) {
            $headingText = Get-AtxHeadingText $line
            if (-not [string]::IsNullOrEmpty($headingText)) {
                $clean = Clean-HeadingText $headingText
                if (-not [string]::IsNullOrEmpty($clean)) {
                    $baseSlug = ConvertTo-Slug $clean
                    if ($baseSlug.Length -gt 0) {
                        $slug = $baseSlug
                        $suffix = 0
                        while ($headingSlugs.Contains($slug)) {
                            $suffix++
                            $slug = "$baseSlug-$suffix"
                        }
                        [void]$headingSlugs.Add($slug)
                        [void]$anchorSet.Add($slug)
                    }
                }
            }
        }

        if ($line.Contains('<')) {
            $cm = Remove-InlineCode $line $false
            if ($cm.Contains('<')) {
                foreach ($tagMatch in $tagPattern.Matches($cm)) {
                    $tag = $tagMatch.Value
                    foreach ($am in $attrPattern.Matches($tag)) {
                        $val = ''
                        for ($g = 2; $g -le 4; $g++) {
                            if ($am.Groups[$g].Success -and $am.Groups[$g].Value.Length -gt 0) {
                                $val = $am.Groups[$g].Value
                                break
                            }
                        }
                        if ($val.Length -gt 0) {
                            [void]$anchorSet.Add($val)
                        }
                    }
                }
            }
        }
    }
}

# --- Source validation pass -----------------------------------------------

$script:IssueFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$SeenTriggers = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$knownAliases = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($alias in @('db', 'profile', 'research', 'reflect', 'handoff', 'issue', 'kanban', 'scan', 'latency', 'grill', 'spike', 'retro', 'design', 'brainstorm', 'init', 'init-repo', 'task', 'update', 'refresh', 'execution-control')) {
    [void]$knownAliases.Add($alias)
}

function Test-FileReference {
    param(
        [string]$SourceRel,
        [string]$RefType,
        [string]$RefPath,
        [int]$LineNumber
    )
    if (-not (Get-RootTargetExists $RefPath)) {
        Write-Host "  ❌ BROKEN: ${SourceRel}:$LineNumber" -ForegroundColor Red
        Write-Host "     Type: $RefType" -ForegroundColor DarkGray
        Write-Host "     Missing: $RefPath`n" -ForegroundColor DarkGray
        $script:ErrorCount++
        [void]$script:IssueFiles.Add($SourceRel)
        return $false
    }
    return $true
}

$refPatterns = @(
    @{ Type = 'Template'; Regex = [regex]::new('\.promptkit/templates/([A-Za-z0-9_-]+\.md)'); OutPrefix = 'templates/' },
    @{ Type = 'Workflow'; Regex = [regex]::new('\.promptkit/workflows/([A-Za-z0-9_-]+\.md)'); OutPrefix = 'workflows/' },
    @{ Type = 'Protocol'; Regex = [regex]::new('\.promptkit/protocols/([A-Za-z0-9_-]+\.md)'); OutPrefix = 'protocols/' }
)
$relativeTemplateRegex = [regex]::new('(^|[^./])templates/([A-Za-z0-9_-]+\.md)')
$triggerRegex = [regex]::new('pk:([a-z][a-z0-9-]*)')

foreach ($relPath in $AllMarkdownRel) {
    $full = Join-Path $script:PromptKitRoot ($relPath.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
    $lines = [System.IO.File]::ReadAllLines($full)
    $inFence = $false
    $fenceChar = ''
    $fenceLen = 0
    $inComment = $false
    $dir = Get-DirName $relPath
    $linkExempt = Test-LinkExempt $relPath
    $triggerExempt = Test-TriggerScanExempt $relPath

    for ($ln = 0; $ln -lt $lines.Length; $ln++) {
        $raw = $lines[$ln]
        if ($inFence) {
            if (Test-FenceCloseLine $raw $fenceChar $fenceLen) {
                $inFence = $false; $fenceChar = ''; $fenceLen = 0
            }
            continue
        }
        if (-not $inComment -and $fenceStartPattern.IsMatch($raw)) {
            $fo = Get-FenceOpen $raw
            if ($null -ne $fo) {
                $inFence = $true; $fenceChar = $fo.Char; $fenceLen = $fo.Len
                continue
            }
        }
        if ($inComment -or $raw.Contains('<!--')) {
            $commentState = $inComment
            $line = Remove-Comments $raw ([ref]$commentState)
            $inComment = $commentState
        } else {
            $line = $raw
        }
        if ([string]::IsNullOrEmpty($line)) { continue }
        if (-not $inComment -and $fenceStartPattern.IsMatch($line)) {
            $fo = Get-FenceOpen $line
            if ($null -ne $fo) {
                $inFence = $true; $fenceChar = $fo.Char; $fenceLen = $fo.Len
                continue
            }
        }

        $lineNumber = $ln + 1

        # Trigger scan preserves inline-code behavior (existing fixture) while
        # comments and fenced blocks are excluded.
        if (-not $triggerExempt -and $line.Contains('pk:')) {
            foreach ($m in $triggerRegex.Matches($line)) {
                $trigger = $m.Groups[1].Value
                $key = "$relPath`0$trigger"
                if ($SeenTriggers.Add($key)) {
                    $workflowPath = Join-Path $WorkflowsDir "$trigger.md"
                    if (-not (Test-Path -LiteralPath $workflowPath -PathType Leaf) -and -not $knownAliases.Contains($trigger)) {
                        Write-Host "  ⚠️  WARNING: $relPath" -ForegroundColor Yellow
                        Write-Host "     Trigger 'pk:$trigger' may not have matching workflow" -ForegroundColor DarkGray
                        Write-Host "     Expected: workflows/$trigger.md`n" -ForegroundColor DarkGray
                        $script:WarningCount++
                    }
                }
            }
        }

        if ($line.Contains('](') -or $line.Contains('.promptkit') -or $line.Contains('templates/')) {
            # Concrete PromptKit workflow/template/protocol and relative-template
            # references are checked inside inline code too (preserving prior
            # coverage); generic Markdown links stay suppressed inside code.
            if ($line.Contains('.promptkit')) {
                foreach ($rp in $refPatterns) {
                    foreach ($rm in $rp.Regex.Matches($line)) {
                        $refPath = $rp.OutPrefix + $rm.Groups[1].Value
                        [void](Test-FileReference $relPath $rp.Type $refPath $lineNumber)
                    }
                }
            }
            if (-not $line.Contains('.promptkit') -and $line.Contains('templates/')) {
                foreach ($rm in $relativeTemplateRegex.Matches($line)) {
                    $refPath = 'templates/' + $rm.Groups[2].Value
                    [void](Test-FileReference $relPath 'Template (relative)' $refPath $lineNumber)
                }
            }
            $cm = if ($line.Contains('`')) { Remove-InlineCode $line $false } else { $line }
            if (-not $linkExempt -and $cm.Contains('](')) {
                foreach ($link in @(Get-MarkdownLinks $cm)) {
                    $rawLink = $link.Raw
                    $relTarget = if ($link.PathPart.Length -eq 0) { $relPath } else { Resolve-RelPath $dir $link.PathPart }
                    if (-not (Get-RootTargetExists $relTarget)) {
                        Write-Host "  ❌ BROKEN LINK: ${relPath}:$lineNumber" -ForegroundColor Red
                        Write-Host "     Link: $rawLink" -ForegroundColor DarkGray
                        Write-Host ""
                        $script:ErrorCount++
                        [void]$script:IssueFiles.Add($relPath)
                        continue
                    }
                    if ($link.HasFragment -and $link.Fragment.Length -gt 0) {
                        if ($relTarget.ToLowerInvariant().EndsWith('.md', [System.StringComparison]::Ordinal)) {
                            $decodedFrag = Convert-PercentDecoded $link.Fragment
                            if ($decodedFrag.Length -gt 0) {
                                if (-not $AnchorIndex.ContainsKey($relTarget)) {
                                    [void](Initialize-TargetAnchorIndex $relTarget)
                                }
                                $anchorSet = $AnchorIndex[$relTarget]
                                if (-not $anchorSet.Contains($decodedFrag)) {
                                    Write-Host "  ❌ BROKEN ANCHOR: ${relPath}:$lineNumber" -ForegroundColor Red
                                    Write-Host "     Link: $rawLink" -ForegroundColor DarkGray
                                    Write-Host "     Missing anchor: #$decodedFrag`n" -ForegroundColor DarkGray
                                    $script:ErrorCount++
                                    [void]$script:IssueFiles.Add($relPath)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

foreach ($relPath in $AllMarkdownRel) {
    if (-not $script:IssueFiles.Contains($relPath)) {
        Write-Host "  ✅ $relPath" -ForegroundColor Green
    }
}

# Validate template directory completeness from the filesystem inventory
Write-Host "`n📋 Checking template directory completeness..." -ForegroundColor Cyan

$ExpectedTemplateCount = 31
$TemplateInventory = @(Get-ChildItem -Path $TemplatesDir -Filter *.md -File | Sort-Object Name)

if ($TemplateInventory.Count -ne $ExpectedTemplateCount) {
    Write-Host "  ❌ MISSING templates: expected $ExpectedTemplateCount markdown templates, found $($TemplateInventory.Count)" -ForegroundColor Red
    $script:ErrorCount++
}

foreach ($template in $TemplateInventory) {
    $path = Join-Path $TemplatesDir $template.Name
    if ((Get-Item $path).Length -gt 0) {
        Write-Host "  ✅ templates/$($template.Name)" -ForegroundColor Green
    } else {
        Write-Host "  ❌ EMPTY: templates/$($template.Name)" -ForegroundColor Red
        $script:ErrorCount++
    }
}

# Workflows: the inventory is the directory itself; ADR 0002 requires each one
# to carry a reference row in protocols/setup.md.
Write-Host "`n🔄 Checking core workflow files..." -ForegroundColor Cyan

$SetupProtocolPath = Join-Path $ProtocolsDir "setup.md"
$SetupProtocolContent = [System.IO.File]::ReadAllText($SetupProtocolPath)
$ExpectedWorkflowCount = 26
$WorkflowInventory = @(Get-ChildItem -Path $WorkflowsDir -Filter *.md -File | Sort-Object Name)

if ($WorkflowInventory.Count -ne $ExpectedWorkflowCount) {
    Write-Host "  ❌ MISSING workflows: expected $ExpectedWorkflowCount workflows, found $($WorkflowInventory.Count)" -ForegroundColor Red
    $script:ErrorCount++
}

foreach ($workflow in $WorkflowInventory) {
    $path = Join-Path $WorkflowsDir $workflow.Name
    if ((Get-Item $path).Length -eq 0) {
        Write-Host "  ❌ EMPTY: workflows/$($workflow.Name)" -ForegroundColor Red
        $script:ErrorCount++
        continue
    }
    if ($SetupProtocolContent.Contains("workflows/$($workflow.Name)", [System.StringComparison]::Ordinal)) {
        Write-Host "  ✅ workflows/$($workflow.Name)" -ForegroundColor Green
    } else {
        Write-Host "  ❌ UNREGISTERED in protocols/setup.md: workflows/$($workflow.Name)" -ForegroundColor Red
        $script:ErrorCount++
    }
}

# Protocols: same derivation, same registration requirement, setup.md included.
Write-Host "`n📜 Checking protocol files..." -ForegroundColor Cyan

$ExpectedProtocolCount = 9
$ProtocolInventory = @(Get-ChildItem -Path $ProtocolsDir -Filter *.md -File | Sort-Object Name)

if ($ProtocolInventory.Count -ne $ExpectedProtocolCount) {
    Write-Host "  ❌ protocols/: expected $ExpectedProtocolCount protocols, found $($ProtocolInventory.Count)" -ForegroundColor Red
    $script:ErrorCount++
}

foreach ($protocol in $ProtocolInventory) {
    $path = Join-Path $ProtocolsDir $protocol.Name
    if ((Get-Item $path).Length -eq 0) {
        Write-Host "  ❌ EMPTY: protocols/$($protocol.Name)" -ForegroundColor Red
        $script:ErrorCount++
        continue
    }
    if ($SetupProtocolContent.Contains("protocols/$($protocol.Name)", [System.StringComparison]::Ordinal)) {
        Write-Host "  ✅ protocols/$($protocol.Name)" -ForegroundColor Green
    } else {
        Write-Host "  ❌ UNREGISTERED in protocols/setup.md: protocols/$($protocol.Name)" -ForegroundColor Red
        $script:ErrorCount++
    }
}

# Summary
Write-Host "`n" -NoNewline
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor DarkGray
Write-Host "📊 Validation Summary" -ForegroundColor Cyan
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor DarkGray

if ($script:ErrorCount -eq 0 -and $script:WarningCount -eq 0) {
    Write-Host "`n✅ All references valid! No broken links found." -ForegroundColor Green
    Write-Host "   PromptKit OS is ready for production use.`n" -ForegroundColor Green
    exit 0
} else {
    Write-Host ""
    if ($script:ErrorCount -gt 0) {
        Write-Host "  ❌ Errors: $script:ErrorCount" -ForegroundColor Red
    }
    if ($script:WarningCount -gt 0) {
        Write-Host "  ⚠️  Warnings: $script:WarningCount" -ForegroundColor Yellow
    }
    Write-Host ""

    if ($script:ErrorCount -gt 0) {
        Write-Host "❌ Validation failed. Fix broken references before deployment.`n" -ForegroundColor Red
        exit 1
    } elseif ($Strict) {
        Write-Host "❌ Validation failed (strict): $script:WarningCount warning(s). Fix or justify them before deployment.`n" -ForegroundColor Red
        exit 1
    } else {
        Write-Host "⚠️  Validation passed with warnings. Review recommended.`n" -ForegroundColor Yellow
        exit 0
    }
}
