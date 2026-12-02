<#
Script            : One-time repository initialization
FileName          : Initialize-Repo.ps1
Author            : Philippe Addelia
Created           : 2026-12-02 14:30 EST
Modified          : 2026-12-02 14:30 EST
Preferred Location: Gov-Shutdown\scripts
Version           : 1.0.0
Purpose           : git init on main, first commit, optional GitHub remote. Safe to re-run - skips steps already done.
#>
#Requires -Version 7.2
[CmdletBinding()]
param(
    # e.g. https://github.com/paddelia1/Gov-Shutdown.git - leave empty to skip
    [string]$RemoteUrl
)

$ErrorActionPreference = 'Stop'
$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
Push-Location $repoRoot
try {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'git is not on PATH.' }

    if (-not (Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
        git init -b main | Out-Host
    }
    else {
        Write-Host "Repo already initialized at $($repoRoot)"
    }

    git add -A
    $pending = git status --porcelain
    if ($pending) {
        git commit -m 'Initial scaffold - Gov-Shutdown 1.0.0' | Out-Host
    }

    if (-not [string]::IsNullOrWhiteSpace($RemoteUrl)) {
        $existing = git remote
        if ($existing -notcontains 'origin') { git remote add origin $RemoteUrl }
        git push -u origin main | Out-Host
    }

    git log --oneline -n 3 | Out-Host
}
finally {
    Pop-Location
}
