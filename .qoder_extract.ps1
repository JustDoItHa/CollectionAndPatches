Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead('E:\GamesData\dst\dedicated-server-m\data\databundles\scripts.zip')
$want = @('scripts/components/moonbeastspawner.lua','scripts/prefabs/moonbase.lua','scripts/worldtiledefs.lua')
New-Item -ItemType Directory -Force .qoder_dst | Out-Null
foreach ($e in $zip.Entries) {
    if ($want -contains $e.FullName) {
        $dest = Join-Path (Get-Location) ('.qoder_dst\' + ($e.FullName -replace '/','_'))
        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
        Write-Host "extracted: $dest"
    }
}
foreach ($e in $zip.Entries) {
    if ($e.FullName -like 'scripts/*.lua' -and $e.FullName -notlike '*prefabs*' -and $e.FullName -notlike '*components*') {
        $sr = New-Object IO.StreamReader($e.Open())
        $txt = $sr.ReadToEnd(); $sr.Close()
        if ($txt -match 'function IsLandTile') { Write-Host ("IsLandTile defined in: " + $e.FullName) }
    }
}
$zip.Dispose()