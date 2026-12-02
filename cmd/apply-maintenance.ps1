#!/usr/bin/env pwsh
# Enter or leave HTTP maintenance mode via maintenance-svc (Keycloak).
# Selects a primary service, then multi-selects related services (upstreams / dependents).
# For type: HTTP, maintenance-svc flips MAINTENANCE_<project> on internal + external Caddy.
# Usage: ./cmd/apply-maintenance.ps1
# Redirect URI: settings.cfg LOCAL.KEYCLOAK.OAUTH_REDIRECT_URL
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/Keycloak.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-maintenance', 'started')

    $maintenanceUrl = $Env.Get('MAINTENANCE_SVC_URL')
    if ([string]::IsNullOrWhiteSpace($maintenanceUrl)) {
        $maintenanceUrl = 'https://maintenance.nottinfra.co.uk'
    }
    $maintenanceUrl = $maintenanceUrl.TrimEnd('/')

    $kc = [Keycloak]::new($Env, $Settings)
    Write-Host "[+] Authenticating via browser against $($kc.RealmBase()) (redirect $($kc.RedirectUri))"
    $token = $kc.BrowserToken()
    $headers = @{
        Authorization = "Bearer $token"
        Accept        = 'application/json'
    }

    Write-Host "[+] Fetching registered services from $maintenanceUrl"
    $list = Invoke-RestMethod -Method Get -Uri "$maintenanceUrl/v1/services" -Headers $headers
    $services = @()
    if ($list -is [System.Array]) {
        $services = @($list)
    }
    elseif ($list.services) {
        $services = @($list.services)
    }
    elseif ($list.items) {
        $services = @($list.items)
    }
    if ($services.Count -eq 0) {
        throw '[!] no services registered — run apply-dependencies.ps1 in each project first'
    }

    Write-Host ''
    Write-Host 'Registered services:'
    for ($i = 0; $i -lt $services.Count; $i++) {
        $s = $services[$i]
        $name = if ($s.service) { [string]$s.service } elseif ($s.name) { [string]$s.name } else { [string]$s }
        $flag = if ($s.maintenance_enabled -eq $true -or $s.enabled -eq $true) { ' [IN MAINTENANCE]' } else { '' }
        Write-Host ("  {0}) {1}{2}" -f ($i + 1), $name, $flag)
    }

    $choice = Read-Host "Choose primary service [1-$($services.Count)]"
    if (-not $choice) { throw '[!] choice required' }
    $primaryIdx = 0
    if (-not [int]::TryParse($choice, [ref]$primaryIdx)) { throw "[!] invalid choice: $choice" }
    if ($primaryIdx -lt 1 -or $primaryIdx -gt $services.Count) { throw "[!] choice out of range: $choice" }
    $primaryIdx = $primaryIdx - 1

    $primary = $services[$primaryIdx]
    $primaryName = if ($primary.service) { [string]$primary.service } elseif ($primary.name) { [string]$primary.name } else { [string]$primary }

    Write-Host ''
    Write-Host 'Mode:'
    Write-Host '  1) enter maintenance'
    Write-Host '  2) leave maintenance'
    $modeChoice = Read-Host 'Choose [1-2]'
    $enabled = $false
    switch ($modeChoice) {
        '1' { $enabled = $true }
        '2' { $enabled = $false }
        default { throw "[!] invalid mode: $modeChoice" }
    }

    $related = [System.Collections.Generic.List[string]]::new()
    $up = @()
    if ($primary.dependencies -and $primary.dependencies.upstream) {
        $up = @($primary.dependencies.upstream)
    }
    foreach ($u in $up) {
        $n = [string]$u.service
        if ($n -and $n -ne $primaryName -and -not $related.Contains($n)) { $related.Add($n) }
    }
    foreach ($s in $services) {
        $n = if ($s.service) { [string]$s.service } elseif ($s.name) { [string]$s.name } else { continue }
        if ($n -eq $primaryName) { continue }
        $theirUp = @()
        if ($s.dependencies -and $s.dependencies.upstream) {
            $theirUp = @($s.dependencies.upstream)
        }
        foreach ($u in $theirUp) {
            if ([string]$u.service -eq $primaryName) {
                if (-not $related.Contains($n)) { $related.Add($n) }
                break
            }
        }
    }

    $selected = [System.Collections.Generic.List[string]]::new()
    [void]$selected.Add($primaryName)

    if ($related.Count -gt 0) {
        Write-Host ''
        Write-Host "Related services for ${primaryName}:"
        for ($i = 0; $i -lt $related.Count; $i++) {
            Write-Host ("  {0}) {1}" -f ($i + 1), $related[$i])
        }
        Write-Host 'Also apply to related services?'
        Write-Host '  Enter comma-separated numbers (e.g. 1,3), or leave blank for none.'
        $raw = (Read-Host 'Services').Trim()
        if ($raw) {
            foreach ($part in ($raw -split ',')) {
                $t = $part.Trim()
                if (-not $t) { continue }
                $idx = 0
                if (-not [int]::TryParse($t, [ref]$idx)) { throw "[!] invalid selection: $t" }
                if ($idx -lt 1 -or $idx -gt $related.Count) { throw "[!] selection out of range: $t" }
                $n = $related[$idx - 1]
                if (-not $selected.Contains($n)) { [void]$selected.Add($n) }
            }
        }
    }
    else {
        Write-Host '[i] no related upstream/dependent services in the registry'
    }

    $action = if ($enabled) { 'ENTER' } else { 'LEAVE' }
    Write-Host ''
    Write-Host "[?] $action maintenance for: $($selected -join ', ')"
    if ((Read-Host 'Confirm? [y/N]') -notmatch '^[yY]$') {
        Write-Host '[i] aborted'
        $os.Step('apply-maintenance', 'aborted', @{ services = ($selected -join ',') })
        return
    }

    $bodyObj = @{
        services = @($selected)
        enabled  = $enabled
    }
    $body = $bodyObj | ConvertTo-Json -Depth 5 -Compress
    $uri = "$maintenanceUrl/v1/maintenance"
    Write-Host "[+] POST $uri"
    try {
        $resp = Invoke-RestMethod -Method Post -Uri $uri -Headers (@{
                Authorization  = "Bearer $token"
                'Content-Type' = 'application/json'
                Accept         = 'application/json'
            }) -Body $body
    }
    catch {
        $detail = $_.Exception.Message
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
            $detail = $_.ErrorDetails.Message
        }
        throw "[!] maintenance update failed: $detail"
    }

    Write-Host "[+] Done — maintenance enabled=$enabled for $($selected -join ', ')"
    if ($resp) {
        Write-Host "    response: $($resp | ConvertTo-Json -Depth 4 -Compress)"
    }
    $os.Step('apply-maintenance', 'succeeded', @{
            enabled  = $enabled
            services = ($selected -join ',')
        })
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-maintenance', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-maintenance', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAA6PswAwPqiyOI
# p9mrycf57EabIW6SiLPwcKrE2f0GKaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
# R/b0C5YxX/PjyDAKBggqhkjOPQQDAjAgMR4wHAYDVQQDExVOb3R0SW5mcmEgSW50
# ZXJuYWwgQ0EwHhcNMjYwNzI3MjM0NDE1WhcNMjcwNzI3MjM0NDE1WjAlMSMwIQYD
# VQQDExpOT1RUSU5GUkEgTElNSVRFRCBTT0ZUV0FSRTCCAiIwDQYJKoZIhvcNAQEB
# BQADggIPADCCAgoCggIBAKRICuzioM/pLsdWW/uV0Hl7Y5FHNBPTEl3X/oGK+BAi
# kC0es0CLXLykWpsJ/f9ldyyHlMzwUR1zEIhCZXEyo+uqQ8B1yWke7rQ4wkWE6/DU
# htCLSiySkf/KB389/ptcEM+jJ48DQGi0+8K6QQ02vEOAQKLfxA4Rrnl5BYY+nnNs
# Rpa+B6K40i/aFAsc60gbG3SGQePzuHHbPl6CE5AzQNY2WBpY77aonZ830RM5AsS4
# Xe7P8cDJ7Gahw6ZjLEriCaR3xBytPy63RiZdW8upuQ0AIFz4/8GVRYuOJ1wGeU53
# b0OZhj/6Z481Zry0VcBvGfHidIVkQKbWZQ2QWdkSBbSAIR92tKpSqSDy4VQYQ4RO
# l3NY/QHkJsAl6EGzQ514P+qUzkSyxgSNHZFCknqTu6gXtemaCUC7z/eLZDibw+mg
# yAuyLTZoeAlDPaHT4FOPfB8pn6UuGb/LwJwFlBHGAkaYlfAkx3BJYIsQpfPwKxfN
# Ufds8LMYArJlFZJnJ1EmJSE+qIu0cN7SyuFDAdGszrVjltYswzAfhE0NRQQm4HiG
# CWG9ZxDD1TxbhvEecgJCOMy/dZCcjEEzq4wZxSVPicn0QowKDWHy1GpgdR3pT+Ok
# zuIBpfEeXW5uW9e0yoOzwOnh1XCRp8hv+B4l4RvTEl3ccZ+PcmAcsLHODqvW4vmT
# AgMBAAGjQTA/MA4GA1UdDwEB/wQEAwIFoDAMBgNVHRMBAf8EAjAAMB8GA1UdIwQY
# MBaAFKF88Blhy5xs0hQfn4medNFL3FoXMAoGCCqGSM49BAMCA0gAMEUCIQDwlWDa
# ojXZG8h5O2XzW/IG9h+GUKAmx8SCd7NuhB0SUAIgJkQlleqNoGkPuDyi08MuVI36
# ezJPirlP+IxtyaFnz10xggMHMIIDAwIBATA1MCAxHjAcBgNVBAMTFU5vdHRJbmZy
# YSBJbnRlcm5hbCBDQQIRAJ+3kgs9xEf29AuWMV/z48gwCwYJYIZIAWUDBAIBoHww
# EAYKKwYBBAGCNwIBDDECMAAwGQYJKoZIhvcNAQkDMQwGCisGAQQBgjcCAQQwHAYK
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIHon29y4
# 3uC4/AhzODw+TSB9/cTpaXtrymZhPbvH5OJDMAsGCSqGSIb3DQEBAQSCAgBSX1B3
# R1Q7Esnbc5tIk2cIJHzTIjG83zwA5o9m+/ZJqbQLBgO6vCwFlv0xOd0QWNWumwfb
# 0Aoq3QsRC7WxrK2GANDFYkbCnZGPWmcdFs71ajrnrpHlXav1tt8k5g+csefxibW6
# kwoDQlwR5zu4g3HHObbZRRqSU7P8Pf8gWfz27sVuJOAzaR5jXLiu8t7/iW6c3AuU
# LCd4xitKGAiV2c79eaSNFzQVhdKF0o3iZ+kMlzkUpyeQ0LNZVdEvuYjZW0zZZ8dI
# VQHDoWxOkaRpPVQH6QyWYaoHFDtsXf/Foe7QjB+b8H/b/tz4g+gV95YUjnA5RNAh
# tBkdIcwrdEZxVmwWZ6Cy4U2z/TrgdL1b1ipvtL1RE8b7UxBjbd+3A6mhjkb/u6Fp
# Zhy4A3rEI9+beGnBKT7FGaMLmW/vfsyzqSNDCgM3FhEP/4/qe40lGZSDXJ5OxsZk
# TFM09HXXPy+DibHL/4Sqe8j3sQwdBsw19ESTm+6WI/CeytZM2kjrAYEg67SOotGV
# QkXHW2jGqy9SHL5DayP4OPo36qhorHiPc4XXaF5eDcUi+6Hrvf/2Fuag0JiM28sv
# TKCXRJ+AP5zMQhyz4Dn3k4AmAW+QIlOAu/Dk3GyMMQlXwGVKlLhendZYwyzJ6+Pi
# 4WF/fJh472Rp+bMLY5ddVQcU1x1gke1L0OCUA6ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
