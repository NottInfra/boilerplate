#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/OpenSearchDashboards.ps1"
. "$PSScriptRoot/lib/Grafana.ps1"
. "$PSScriptRoot/lib/DefectDojo.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-dashboards', 'started')

    $dirs = @('dashboards/grafana', 'dashboards/opensearch')
    $hasAny = $false
    foreach ($d in $dirs) {
        if (Test-Path $d) {
            $hasAny = [bool](Get-ChildItem $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 0 })
            if ($hasAny) { break }
        }
    }
    if (-not $hasAny) { throw '[!] No dashboards found under dashboards/{grafana,opensearch}/' }

    Write-Host "[+] Applying dashboards (ENV=$($Env.Name), project=$($Project.Require('project')))"

    [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-logging", $Http).Ensure()
    [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http).Ensure()

    if ((Get-ChildItem 'dashboards/opensearch' -Filter '*.ndjson' -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 0 })) {
        [OpenSearchDashboards]::new($Project, $Env).ImportDir('dashboards/opensearch')
    }

    if ((Get-ChildItem 'dashboards/grafana' -Filter '*.json' -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 0 })) {
        [Grafana]::new($Project, $Env).ImportDir('dashboards/grafana')
    }

    if (-not $Env.Get('DEFECT_DOJO_ENGAGEMENT_ID')) {
        try {
            $dojo = [DefectDojo]::new($Project, $Env, $Http)
            $engId = $dojo.EnsureEngagement()
            Write-Host ''
            Write-Host "[i] Add this to $($Env.LoadedFile):"
            Write-Host "    DEFECT_DOJO_ENGAGEMENT_ID=$engId"
        }
        catch {
            Write-Host "[i] Defect Dojo skipped: $($_.Exception.Message)"
        }
    }

    Write-Host '[+] Done — dashboards'
    $os.Step('apply-dashboards', 'succeeded')
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-dashboards', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-dashboards', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAYgrnJO99OBbod
# niKPZ9aZujrJkpqKAJKRzbycPRTJraCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIMDafWKD
# X8RLnbUi9m49XxmlNh7NbNd5G9oBdSEgHiifMAsGCSqGSIb3DQEBAQSCAgA4smy0
# WzlcgbS6VzEhBqM0Wy4aFz0OXv7q5uHMJ/c61973WKdpQ2wd58zHkvDt7TOf0N4P
# JkLi1EW0uvDomMt/hGC8s2OcyELQXADNF8wW2HfaQ6jBmQ4PEMJzxRmJVFfslNnR
# qeDVfeX3ZEVx4nisDTiAnfDmV4MQ0fkCZ2FpLOj17fKmJa+F3124xVJ3zid4AGQl
# KMqqrJVyA7hiawUApFnD+lu5bzfdA5YlQcaK3/jx6pJDVn/Ynej47TGnOmI+kvYG
# 4xlPXv4IikHZVYWlrVZl0NfSidY+8L9wJrzQlGEKMbEenMaiQyGSd2JASxawOWwU
# xkD/oqbGdAMh7BWtepK9j2VZpAj2XxKk0Y6aHDCkk1mydTdpLjxFowJZJTdyymdn
# Om0XtG2s7CaMLY5FoL9fGfze7VTvBPlxOsoFHwDh5Cpv/VAB0Jgq43UTHE3SiafE
# uDTroqwbbqSjO/yiGmEbIq5v8/bcfORB2gRsieGtYNJqN1Kh9H8ppJhSejjRWaxT
# yx7lztcn1HHfgK8oxZdVV+fAU0I+75QALSIe54ZIFCEWz/QCReuQORq6EDAFAXkt
# LNMKNJw7riw+LYba3Vrj5gucFrisfz6J5WaRRbwFCCu4dUBNo4PlxywLSBVaQyzI
# t8kkvMb4TgJYGsOi0hK1vY/U4EMnZiCDn6B4iaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
