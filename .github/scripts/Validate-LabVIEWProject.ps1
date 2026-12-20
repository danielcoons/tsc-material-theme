$ErrorActionPreference = 'Stop'
$workspace = [IO.Path]::GetFullPath($env:GITHUB_WORKSPACE)

function Get-ProjectFilePath {
    param([Parameter(Mandatory)][string]$RelativePath, [Parameter(Mandatory)][string]$Description)
    if ([string]::IsNullOrWhiteSpace($RelativePath)) { throw "$Description path was not configured." }
    if ([IO.Path]::IsPathRooted($RelativePath)) { throw "$Description must be a relative path: $RelativePath" }
    $fullPath = [IO.Path]::GetFullPath((Join-Path $workspace $RelativePath))
    $prefix = $workspace.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $fullPath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { throw "$Description path must remain inside the repository: $RelativePath" }
    $fullPath
}

foreach ($item in @(
    @{ Path = $env:VIPB_PATH; Description = 'VIPB' },
    @{ Path = $env:LABVIEW_PROJECT_PATH; Description = 'LabVIEW project' },
    @{ Path = $env:TEST_PROJECT_PATH; Description = 'LUnit test project' }
)) {
    $path = Get-ProjectFilePath -RelativePath $item.Path -Description $item.Description
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Required $($item.Description) is missing: $path" }
    Write-Host "Found $($item.Description): $path"
}

if ([string]::IsNullOrWhiteSpace($env:VIPC_PATH)) {
    Write-Host 'No VIPC configured. Skipping VIPC validation.'
    exit 0
}
$vipcPath = Get-ProjectFilePath -RelativePath $env:VIPC_PATH -Description 'VIPC'
if (-not (Test-Path -LiteralPath $vipcPath -PathType Leaf)) { throw "Configured VIPC is missing: $vipcPath" }
Add-Type -AssemblyName System.IO.Compression
$archive = [IO.Compression.ZipFile]::OpenRead($vipcPath)
try {
    $entry = $archive.GetEntry('config.xml')
    if ($null -eq $entry) { throw 'VIPC archive does not contain config.xml.' }
    $stream = $entry.Open()
    try {
        $settings = [Xml.XmlReaderSettings]::new()
        $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $reader = [Xml.XmlReader]::Create($stream, $settings)
        try { $xml = [Xml.XmlDocument]::new(); $xml.XmlResolver = $null; $xml.Load($reader) } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
    if ($null -eq $xml.DocumentElement) { throw 'VIPC config.xml does not contain a valid XML document element.' }
} finally { $archive.Dispose() }
Write-Host 'LabVIEW project validation passed.'
