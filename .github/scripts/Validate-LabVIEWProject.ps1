$ErrorActionPreference = 'Stop'

$workspace = [System.IO.Path]::GetFullPath($env:GITHUB_WORKSPACE)

function Get-ProjectFilePath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RelativePath,

        [Parameter(Mandatory = $true)]
        [string]$Description
    )

    if ([string]::IsNullOrWhiteSpace($RelativePath)) {
        throw "$Description path was not configured."
    }

    if ([System.IO.Path]::IsPathRooted($RelativePath)) {
        throw "$Description must be a relative path: $RelativePath"
    }

    $fullPath = [System.IO.Path]::GetFullPath(
        (Join-Path $workspace $RelativePath)
    )

    $workspacePrefix = $workspace.TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar,
        [System.IO.Path]::AltDirectorySeparatorChar
    ) + [System.IO.Path]::DirectorySeparatorChar

    if (-not $fullPath.StartsWith(
        $workspacePrefix,
        [System.StringComparison]::OrdinalIgnoreCase
    )) {
        throw "$Description path must remain inside the repository: $RelativePath"
    }

    return $fullPath
}

# Validate VIPB
$vipbPath = Get-ProjectFilePath `
    -RelativePath $env:VIPB_PATH `
    -Description 'VIPB'

if (-not (Test-Path -LiteralPath $vipbPath -PathType Leaf)) {
    throw "Required VIPB is missing: $vipbPath"
}

Write-Host "Found VIPB: $vipbPath"

# Validate optional VIPC
if ([string]::IsNullOrWhiteSpace($env:VIPC_PATH)) {
    Write-Host "No VIPC configured. Skipping VIPC validation."
    exit 0
}

$vipcPath = Get-ProjectFilePath `
    -RelativePath $env:VIPC_PATH `
    -Description 'VIPC'

if (-not (Test-Path -LiteralPath $vipcPath -PathType Leaf)) {
    throw "Configured VIPC is missing: $vipcPath"
}

Write-Host "Found VIPC: $vipcPath"

# VIPC files are ZIP archives containing config.xml.
Add-Type -AssemblyName System.IO.Compression

$archive = [System.IO.Compression.ZipFile]::OpenRead($vipcPath)

try {
    $configEntry = $archive.GetEntry('config.xml')

    if ($null -eq $configEntry) {
        throw "VIPC archive does not contain config.xml."
    }

    $stream = $configEntry.Open()

    try {
        $settings = [System.Xml.XmlReaderSettings]::new()
        $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null

        $xmlReader = [System.Xml.XmlReader]::Create($stream, $settings)

        try {
            $configXml = [System.Xml.XmlDocument]::new()
            $configXml.XmlResolver = $null
            $configXml.Load($xmlReader)
        }
        finally {
            $xmlReader.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }

    if ($null -eq $configXml.DocumentElement) {
        throw "VIPC config.xml does not contain a valid XML document element."
    }

    Write-Host "VIPC archive and config.xml validated successfully."
}
finally {
    $archive.Dispose()
}

Write-Host "LabVIEW project validation passed."