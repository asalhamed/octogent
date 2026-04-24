# octogent-profile.ps1
# PowerShell helpers for working with Octogent.
# Source this from your $PROFILE to get the functions/aliases, e.g.:
#   . "$env:USERPROFILE\Octogent\octogent-profile.ps1"

function Start-Octogent {
    <#
    .SYNOPSIS
        Start the Octogent dashboard in a project directory, initializing one if needed.
    .PARAMETER Path
        Project directory. Defaults to the current location.
    .PARAMETER Name
        Project name to pass to `octogent init` when scaffolding a new project.
        Defaults to the directory's leaf name.
    .EXAMPLE
        octogent-here                  # start in current dir if already a project
        octogent-here D:\work\api      # cd there, init if missing, start
        octogent-here . -Name backend  # init current dir as "backend", start
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position=0)]
        [string]$Path = $PWD.Path,
        [string]$Name
    )

    if (-not (Get-Command octogent -ErrorAction SilentlyContinue)) {
        Write-Error "octogent is not on PATH. Run install-octogent.ps1 first."
        return
    }

    $resolved = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).Path
    $marker   = Join-Path $resolved '.octogent\project.json'

    if (-not (Test-Path -LiteralPath $marker)) {
        $explicitIntent = $PSBoundParameters.ContainsKey('Path') -or $PSBoundParameters.ContainsKey('Name')
        if (-not $explicitIntent) {
            Write-Host "Octogent: no .octogent/ under $resolved" -ForegroundColor Yellow
            Write-Host "Usage:"
            Write-Host "  octogent-here <project-path> [-Name <name>]   # init + start" -ForegroundColor DarkGray
            Write-Host "  octogent init <name>                          # init only" -ForegroundColor DarkGray
            Write-Host "  cd <project>; octogent                        # start an existing project" -ForegroundColor DarkGray
            return
        }
        $projectName = if ($Name) { $Name } else { Split-Path -Leaf $resolved }
        Push-Location -LiteralPath $resolved
        try {
            & octogent init $projectName
            if ($LASTEXITCODE -ne 0) { throw "octogent init failed (exit $LASTEXITCODE)" }
        } finally { Pop-Location }
    }

    Push-Location -LiteralPath $resolved
    try { & octogent } finally { Pop-Location }
}
Set-Alias -Name octogent-here -Value Start-Octogent -Scope Global -Force

function Get-OctogentStatus {
    <#
    .SYNOPSIS
        Walk up from the current directory and report the enclosing Octogent
        project (if any). Useful to confirm where Octogent will run.
    #>
    [CmdletBinding()]
    param([string]$Path = $PWD.Path)
    $cur = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).Path
    while ($cur -and $cur -ne (Split-Path -Path $cur -Parent)) {
        $marker = Join-Path $cur '.octogent\project.json'
        if (Test-Path -LiteralPath $marker) {
            $data = Get-Content -LiteralPath $marker -Raw | ConvertFrom-Json
            return [PSCustomObject]@{
                Root        = $cur
                DisplayName = $data.displayName
                ProjectId   = $data.projectId
                CreatedAt   = $data.createdAt
            }
        }
        $cur = Split-Path -Path $cur -Parent
    }
    Write-Host "No Octogent project found above $Path" -ForegroundColor DarkGray
}
Set-Alias -Name octogent-status -Value Get-OctogentStatus -Scope Global -Force

function Use-OctogentProject {
    <#
    .SYNOPSIS
        cd into a registered Octogent project by display name or UUID prefix.
    .EXAMPLE
        Use-OctogentProject test-1
        oproj test
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory, Position=0)][string]$NameOrId)

    $lines = & octogent projects 2>$null
    if (-not $lines) { Write-Host "No Octogent projects registered." -ForegroundColor DarkGray; return }

    $matches = foreach ($line in $lines) {
        $trim = $line.Trim()
        if (-not $trim) { continue }
        # `octogent projects` rows look like:  "  <name>  <uuid>  <path>"
        $parts = $trim -split '\s{2,}'
        if ($parts.Count -ge 3) {
            [PSCustomObject]@{
                Name = $parts[0]
                Id   = $parts[1]
                Path = $parts[2]
            }
        }
    }

    $hit = $matches | Where-Object {
        $_.Name -eq $NameOrId -or $_.Id -like "$NameOrId*"
    } | Select-Object -First 1

    if (-not $hit) {
        Write-Host "No project matched '$NameOrId'. Registered projects:" -ForegroundColor Yellow
        $matches | Format-Table Name, Id, Path
        return
    }
    if (-not (Test-Path -LiteralPath $hit.Path)) {
        Write-Warning "Project path no longer exists: $($hit.Path)"
        return
    }
    Set-Location -LiteralPath $hit.Path
    Write-Host "[$($hit.Name)] $($hit.Path)" -ForegroundColor Cyan
}
Set-Alias -Name oproj -Value Use-OctogentProject -Scope Global -Force
