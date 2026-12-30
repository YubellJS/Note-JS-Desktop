param([string]$Version = '2.0.0.0', [string]$MakeAppx = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (!$MakeAppx) {
    $toolPackage = Get-AppxPackage '*MSIXPackagingTool*' | Select-Object -First 1
    if ($toolPackage) {
        # WindowsApps may deny direct execution of the bundled SDK tools.
        $sdkCopy = Join-Path $root 'build/msix-sdk'
        New-Item -ItemType Directory -Path $sdkCopy -Force | Out-Null
        Get-ChildItem -LiteralPath (Join-Path $toolPackage.InstallLocation 'SDK') |
            Copy-Item -Destination $sdkCopy -Recurse -Force
        $MakeAppx = Join-Path $sdkCopy 'makeappx.exe'
    }
}
if (!$MakeAppx -or !(Test-Path -LiteralPath $MakeAppx)) { throw 'MakeAppx no encontrado. Instalar MSIX Packaging Tool o indicar -MakeAppx.' }
if ($Version -notmatch '^\d+\.\d+\.\d+\.0$') { throw 'La version para Store debe tener cuatro partes y terminar en .0.' }
$exe = Join-Path $root 'dist/NoteJS.exe'
if (!(Test-Path -LiteralPath $exe)) { throw 'Primero compilar dist/NoteJS.exe.' }
$stage = Join-Path $root ('build/msix-' + [guid]::NewGuid().ToString('N'))
$assets = Join-Path $stage 'Assets'
New-Item -ItemType Directory -Path $assets -Force | Out-Null
Copy-Item -LiteralPath $exe -Destination (Join-Path $stage 'NoteJS.exe')
Add-Type -AssemblyName System.Drawing
$icon = [System.Drawing.Icon]::new((Join-Path $root 'public/icon.ico'), 256, 256)
$source = $icon.ToBitmap()
try {
    foreach ($size in @(44, 50, 150)) {
        $bitmap = [System.Drawing.Bitmap]::new($size, $size)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.DrawImage($source, 0, 0, $size, $size)
            $bitmap.Save((Join-Path $assets "Logo$size.png"), [System.Drawing.Imaging.ImageFormat]::Png)
        } finally { $graphics.Dispose(); $bitmap.Dispose() }
    }
} finally { $source.Dispose(); $icon.Dispose() }
$manifest = @"
<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
 xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10"
 xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities"
 IgnorableNamespaces="uap rescap">
 <Identity Name="YBStudio.NoteJS" Publisher="CN=7369B417-3B0D-4494-ADA5-E2C2A21E6475" Version="$Version" ProcessorArchitecture="x64" />
 <Properties><DisplayName>Note JS</DisplayName><PublisherDisplayName>YB Studio</PublisherDisplayName><Logo>Assets\Logo50.png</Logo></Properties>
 <Resources><Resource Language="es-ES"/><Resource Language="en-US"/></Resources>
 <Dependencies><TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.19041.0" MaxVersionTested="10.0.26100.0"/></Dependencies>
 <Applications>
  <Application Id="NoteJS" Executable="NoteJS.exe" EntryPoint="Windows.FullTrustApplication">
   <uap:VisualElements DisplayName="Note JS" Description="Notas y organizacion personal" BackgroundColor="transparent" Square150x150Logo="Assets\Logo150.png" Square44x44Logo="Assets\Logo44.png"/>
  </Application>
 </Applications>
 <Capabilities><rescap:Capability Name="runFullTrust"/></Capabilities>
</Package>
"@
[System.IO.File]::WriteAllText((Join-Path $stage 'AppxManifest.xml'), $manifest, [System.Text.UTF8Encoding]::new($false))
$output = Join-Path $root "dist/NoteJS_${Version}_x64.msix"
& $MakeAppx pack /o /d $stage /p $output
if ($LASTEXITCODE -ne 0) { throw "MakeAppx fallo: $LASTEXITCODE" }
Write-Output "MSIX para Partner Center: $output"
