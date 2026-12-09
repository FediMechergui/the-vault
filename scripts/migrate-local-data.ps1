param([Parameter(Mandatory=$true)][string]$From)
# Run in the NEW checkout after stopping both old and new local servers.
# Copies private local data only; refuses to overwrite an initialized destination.
$ErrorActionPreference = 'Stop'
$vaultDestination = [IO.Path]::GetFullPath((Split-Path $PSScriptRoot -Parent))
$vaultSource = (Resolve-Path -LiteralPath $From).Path
if ($vaultSource.TrimEnd('\') -eq $vaultDestination.TrimEnd('\')) { throw 'Choose the OLD installation folder.' }
if (-not (Test-Path -LiteralPath (Join-Path $vaultSource 'scripts\start.py'))) { throw 'Source is not a THE VAULT installation.' }
$vaultPaths = @('.env', 'infra\certs', '.local\vault.db', '.local\server-id', 'assets\custom-meme.png')
foreach ($vaultPath in $vaultPaths) {
    $vaultTarget = Join-Path $vaultDestination $vaultPath
    if ((Test-Path -LiteralPath $vaultTarget -PathType Leaf) -or
        ((Test-Path -LiteralPath $vaultTarget -PathType Container) -and
         (Get-ChildItem -LiteralPath $vaultTarget -File -Recurse | Where-Object Name -ne '.gitkeep'))) {
        throw "Destination already contains $vaultPath. Use a fresh extraction before setup; nothing was copied."
    }
}
foreach ($vaultRequired in @('.env','infra\certs\server.pem','infra\certs\server-key.pem','.local\vault.db','.local\server-id')) {
    if (-not (Test-Path -LiteralPath (Join-Path $vaultSource $vaultRequired))) { throw "Missing source $vaultRequired; nothing was copied." }
}
if ((Test-Path -LiteralPath (Join-Path $vaultSource '.local\vault.db-wal')) -or
    (Test-Path -LiteralPath (Join-Path $vaultSource '.local\vault.db-shm'))) {
    throw 'The source database has an active WAL. Stop the old server cleanly before migration.'
}
foreach ($vaultPath in $vaultPaths) {
    $vaultInput = Join-Path $vaultSource $vaultPath
    if (Test-Path -LiteralPath $vaultInput) {
        $vaultTarget = Join-Path $vaultDestination $vaultPath
        New-Item -ItemType Directory -Path (Split-Path $vaultTarget -Parent) -Force | Out-Null
        if (Test-Path -LiteralPath $vaultInput -PathType Container) {
            New-Item -ItemType Directory -Path $vaultTarget -Force | Out-Null
            Get-ChildItem -LiteralPath $vaultInput -Force | Copy-Item -Destination $vaultTarget -Recurse -Force
        } else {
            Copy-Item -LiteralPath $vaultInput -Destination $vaultTarget
        }
    }
}
Write-Host 'Local account, encrypted templates and PC identity copied. The old folder is unchanged.'
if (Test-Path -LiteralPath (Join-Path $vaultDestination 'runtime\python.exe')) {
    Write-Host 'Now double-click Start THE VAULT.cmd in the new folder.'
} else {
    Write-Host 'Now run scripts/setup.ps1 in the new folder, then start the server.'
}
