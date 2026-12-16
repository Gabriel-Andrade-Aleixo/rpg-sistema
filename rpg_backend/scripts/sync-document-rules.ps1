param(
  [string]$DocumentPath = (Join-Path $PSScriptRoot '..\..\RPG SISTEMA V0.5.2 Beta (N oficial).docx'),
  [switch]$ExportOnly
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression

function Import-DotEnv([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return }
  foreach ($line in Get-Content -LiteralPath $Path) {
    $trimmed = $line.Trim()
    if (-not $trimmed -or $trimmed.StartsWith('#')) { continue }
    $index = $trimmed.IndexOf('=')
    if ($index -lt 1) { continue }
    $name = $trimmed.Substring(0, $index).Trim()
    if (-not [Environment]::GetEnvironmentVariable($name)) {
      [Environment]::SetEnvironmentVariable($name, $trimmed.Substring($index + 1).Trim())
    }
  }
}

function Normalize-Name([string]$Value) {
  $normalized = $Value.Normalize([Text.NormalizationForm]::FormD)
  return (($normalized.ToCharArray() | Where-Object {
    [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne [Globalization.UnicodeCategory]::NonSpacingMark
  }) -join '').ToLowerInvariant().Trim()
}

function Get-Paragraphs([string]$Path) {
  $resolved = (Resolve-Path -LiteralPath $Path).Path
  $stream = [IO.File]::Open($resolved, 'Open', 'Read', 'ReadWrite')
  try {
    $archive = [IO.Compression.ZipArchive]::new($stream, 'Read')
    $reader = [IO.StreamReader]::new($archive.GetEntry('word/document.xml').Open())
    try { [xml]$xml = $reader.ReadToEnd() } finally { $reader.Dispose() }
    $namespace = [Xml.XmlNamespaceManager]::new($xml.NameTable)
    $namespace.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
    $result = [Collections.Generic.List[string]]::new()
    foreach ($paragraph in $xml.SelectNodes('//w:body/w:p | //w:body/w:tbl/w:tr/w:tc/w:p', $namespace)) {
      $text = ($paragraph.SelectNodes('.//w:t', $namespace) | ForEach-Object { $_.InnerText }) -join ''
      if (-not [string]::IsNullOrWhiteSpace($text)) { $result.Add($text.Trim()) }
    }
    return $result.ToArray()
  } finally {
    if ($archive) { $archive.Dispose() }
    $stream.Dispose()
  }
}

function Find-Line([string[]]$Lines, [string]$Name, [int]$StartAt = 0) {
  $target = Normalize-Name $Name
  for ($index = $StartAt; $index -lt $Lines.Count; $index++) {
    if ((Normalize-Name $Lines[$index]) -eq $target) { return $index }
  }
  throw "Seção não encontrada no documento: $Name"
}

function Section-Description([string]$Name, [string[]]$Lines) {
  $body = ($Lines | Select-Object -Skip 1 | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join "`n"
  return "# $Name`n`n$body"
}

function Upsert-Entry([string]$Category, [string]$Name, [string]$Description) {
  if ($ExportOnly) {
    if ($Category -ne 'Racas') { $export[$Category][$Name] = $Description.Split("`n") }
    return
  }
  $payload = @{
    category = $Category
    name = $Name
    description = $Description
    labels = @(@{
      id = "label_$((Normalize-Name $Category) -replace '[^a-z0-9]+', '_')"
      name = $Category
      color = if ($Category -eq 'Classes') { 'blue' } else { 'purple' }
    })
  } | ConvertTo-Json -Depth 20 -Compress
  $script = Join-Path $PSScriptRoot 'upsert-catalog-entry.js'
  $payload | & node $script
  if ($LASTEXITCODE -ne 0) { throw "Falha ao sincronizar $Name no Postgres." }
}

$export = [ordered]@{ Classes = [ordered]@{}; Sistema = [ordered]@{} }
if (-not $ExportOnly) { Import-DotEnv (Join-Path $PSScriptRoot '..\.env') }
if (-not $ExportOnly -and -not $env:DATABASE_URL -and -not $env:POSTGRES_URL) {
  throw 'DATABASE_URL precisa estar configurada.'
}

$lines = Get-Paragraphs $DocumentPath

$sections = @(
  @{ Source = 'Bárbaro'; Card = 'Bárbaro' },
  @{ Source = 'Mago'; Card = 'Mago' },
  @{ Source = 'Arqueiro Espectral (Subclasse de Ranger)'; Card = 'Arqueiro Espectral' },
  @{ Source = 'BARDO — MAESTRO TÁTICO'; Card = 'Maestro Tático' },
  @{ Source = 'CLÉRIGO'; Card = 'Clérigo' },
  @{ Source = 'PALADINO'; Card = 'Paladino' },
  @{ Source = 'LADINO'; Card = 'Ladino' },
  @{ Source = 'RANGER'; Card = 'Ranger' },
  @{ Source = 'BARDO'; Card = 'Bardo' },
  @{ Source = 'LUTADOR'; Card = 'Lutador' },
  @{ Source = 'Espadachim'; Card = 'Espadachim' }
)

$start = Find-Line $lines 'Classes'
for ($index = 0; $index -lt $sections.Count; $index++) {
  $start = Find-Line $lines $sections[$index].Source $start
  $end = if ($index -lt $sections.Count - 1) {
    Find-Line $lines $sections[$index + 1].Source ($start + 1)
  } else {
    Find-Line $lines 'Técnicas de Combate Geral' ($start + 1)
  }
  $slice = $lines[$start..($end - 1)]
  Upsert-Entry 'Classes' $sections[$index].Card (Section-Description $sections[$index].Card $slice)
}

$techniquesStart = Find-Line $lines 'Técnicas de Combate Geral'
$techniquesEnd = Find-Line $lines 'Raças' ($techniquesStart + 1)
$techniquesLines = $lines[$techniquesStart..($techniquesEnd - 1)]
Upsert-Entry 'Sistema' 'Técnicas de Combate Geral' (Section-Description 'Técnicas de Combate Geral' $techniquesLines)

foreach ($section in @(
  @('SISTEMA DE SORTE', 'SISTEMA DE PERÍCIAS', 'Sorte'),
  @('Sistema de Magias', 'MAGIA DIVINA', 'Sistema de Magias'),
  @('MAGIA DIVINA', 'MAGIA DEMONÍACA', 'Humanidade e Divindade'),
  @('SISTEMA DE TURNOS E RODADAS', 'Bárbaro', 'Turnos e Rodadas')
)) {
  $start = Find-Line $lines $section[0]
  $end = Find-Line $lines $section[1] ($start + 1)
  Upsert-Entry 'Sistema' $section[2] (Section-Description $section[2] $lines[$start..($end - 1)])
}

$raceSections = @(
  @{ Source = 'Thri-kreen'; Card = 'Thri-kreen' },
  @{ Source = 'Vedalken'; Card = 'Vedalken' },
  @{ Source = 'Lizardfolk'; Card = 'Lizardfolk' },
  @{ Source = 'Genasi'; Card = 'Genasi' },
  @{ Source = 'Bugbear'; Card = 'Bugbear' },
  @{ Source = 'Elfos'; Card = 'Elfo' }
)

for ($index = 0; $index -lt $raceSections.Count; $index++) {
  $start = Find-Line $lines $raceSections[$index].Source $techniquesEnd
  $end = if ($index -lt $raceSections.Count - 1) {
    Find-Line $lines $raceSections[$index + 1].Source ($start + 1)
  } else {
    $lines.Count
  }
  $slice = $lines[$start..($end - 1)]
  Upsert-Entry 'Racas' $raceSections[$index].Card (Section-Description $raceSections[$index].Card $slice)
}

$corruptionStart = Find-Line $lines 'MAGIA DEMONÍACA'
$corruptionEnd = Find-Line $lines 'Classes' ($corruptionStart + 1)
$corruptionLines = $lines[$corruptionStart..($corruptionEnd - 1)]
Upsert-Entry 'Sistema' 'Corrupção e Magia Demoníaca' (Section-Description 'Corrupção e Magia Demoníaca' $corruptionLines)

if ($ExportOnly) {
  $export | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $PSScriptRoot '../data/document-rules.json') -Encoding utf8NoBOM
} else {
  Write-Host 'Textos sincronizados. Execute npm run sync:rules para publicar os metadados calculáveis.'
}
