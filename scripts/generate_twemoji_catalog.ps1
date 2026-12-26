# Genera mobile/assets/emoji/catalog.json desde Unicode emoji-test.txt (Twemoji / TREVIX).
# Uso: .\scripts\generate_twemoji_catalog.ps1
param(
    [string]$Source = '',
    [string]$Out = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Out) { $Out = Join-Path $root 'mobile\assets\emoji\catalog.json' }
if (-not $Source) {
    $tmp = Join-Path $env:TEMP 'trevix-emoji-test.txt'
    Write-Host 'Descargando emoji-test.txt…'
    Invoke-WebRequest -Uri 'https://www.unicode.org/Public/emoji/latest/emoji-test.txt' -OutFile $tmp -UseBasicParsing
    $Source = $tmp
}
$outDir = Split-Path -Parent $Out
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$map = @{
    'Smileys & Emotion' = 'smileys'
    'People & Body' = 'people'
    'Component' = 'tones'
    'Animals & Nature' = 'animals'
    'Food & Drink' = 'food'
    'Travel & Places' = 'travel'
    'Activities' = 'activities'
    'Objects' = 'objects'
    'Symbols' = 'symbols'
    'Flags' = 'flags'
}
function Has-SkinTone([string]$s) {
    return ($s.IndexOf([char]0xD83C) -ge 0) -and (
        $s.Contains([char]0xDFFB) -or $s.Contains([char]0xDFFC) -or $s.Contains([char]0xDFFD) -or $s.Contains([char]0xDFFE) -or $s.Contains([char]0xDFFF)
    )
}
function To-TwemojiCode([string]$emoji) {
    $cps = New-Object System.Collections.Generic.List[string]
    $i = 0
    $chars = $emoji.ToCharArray()
    while ($i -lt $chars.Length) {
        $c = [int][char]$chars[$i]
        if ($c -ge 0xD800 -and $c -le 0xDBFF -and ($i + 1) -lt $chars.Length) {
            $c2 = [int][char]$chars[$i + 1]
            $cp = 0x10000 + (($c - 0xD800) -shl 10) + ($c2 - 0xDC00)
            $i += 2
        } else {
            $cp = $c
            $i += 1
        }
        if ($cp -eq 0xFE0F) { continue }
        $cps.Add(('{0:x}' -f $cp))
    }
    return ($cps -join '-')
}

$group = ''
$seen = @{}
$bucket = @{}
foreach ($k in @('smileys','people','animals','food','travel','activities','objects','symbols','flags','tones')) {
    $bucket[$k] = @{ e = New-Object System.Collections.Generic.List[string]; u = New-Object System.Collections.Generic.List[string] }
}

Get-Content $Source -Encoding UTF8 | ForEach-Object {
    $line = $_
    if ($line -match '^# group:\s*(.+)$') { $group = $Matches[1].Trim(); return }
    if ($line -notmatch '^([0-9A-F ]+)\s*;\s*(fully-qualified|component)\s*#\s*(\S+)') { return }
    $emoji = $Matches[3]
    $status = $Matches[2]
    $baseCat = $map[$group]
    if (-not $baseCat) { return }
    $cat = $baseCat
    if ($status -eq 'component' -or (Has-SkinTone $emoji)) { $cat = 'tones' }
    $code = To-TwemojiCode $emoji
    if ([string]::IsNullOrWhiteSpace($code) -or $seen.ContainsKey($code)) { return }
    $seen[$code] = $true
    $bucket[$cat].e.Add($emoji)
    $bucket[$cat].u.Add($code)
}

for ($cp = 0x1F1E6; $cp -le 0x1F1FF; $cp++) {
    $u = '{0:x}' -f $cp
    if ($seen.ContainsKey($u)) { continue }
    $seen[$u] = $true
    $bucket.flags.e.Add([char]::ConvertFromUtf32($cp))
    $bucket.flags.u.Add($u)
}

$count = 0
$data = [ordered]@{}
foreach ($k in @('smileys','people','animals','food','travel','activities','objects','symbols','flags','tones')) {
    $data[$k] = @{ e = @($bucket[$k].e); u = @($bucket[$k].u) }
    $count += $bucket[$k].e.Count
}

$meta = [ordered]@{
    unicode = '18.0+ri'
    twemoji = '15.1.0'
    count = $count
    categories = @(
        @{ id = 'smileys'; icon = '😀'; label = 'Caritas y emociones' }
        @{ id = 'people'; icon = '👨‍👩‍👧‍👦'; label = 'Personas y familias' }
        @{ id = 'animals'; icon = '🐶'; label = 'Animales y naturaleza' }
        @{ id = 'food'; icon = '🍔'; label = 'Comida y bebidas' }
        @{ id = 'travel'; icon = '🚗'; label = 'Transporte y lugares' }
        @{ id = 'activities'; icon = '⚽'; label = 'Deportes y actividades' }
        @{ id = 'objects'; icon = '💻'; label = 'Objetos y tecnología' }
        @{ id = 'symbols'; icon = '❤️'; label = 'Símbolos' }
        @{ id = 'flags'; icon = '🇨🇴'; label = 'Banderas' }
        @{ id = 'tones'; icon = '👋'; label = 'Tonos de piel y género' }
    )
    data = $data
}
[System.IO.File]::WriteAllText($Out, ($meta | ConvertTo-Json -Depth 8 -Compress), [System.Text.UTF8Encoding]::new($false))
Write-Host "OK count=$count -> $Out"
