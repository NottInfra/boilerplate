#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

$Env = 'test'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$All = @('gitleaks', 'unit-test', 'semgrep', 'sonar', 'build', 'syft', 'grype', 'trivy', 'deploy')
$env:RELEASE_PIPELINE = 'test'

. (Join-Path $PSScriptRoot 'lib/Tuf.ps1')
. (Join-Path $PSScriptRoot 'lib/Ca.ps1')
. (Join-Path $PSScriptRoot 'lib/Http.ps1')
. (Join-Path $PSScriptRoot 'lib/Vault.ps1')
. (Join-Path $PSScriptRoot 'lib/Yaml.ps1')

$step = if ($args[0]) { $args[0] } else { 'all' }
if ($step -eq 'scan') { $step = 'trivy' }

$known = @('all', 'scan') + $All
if ($step -notin $known) {
    Write-Error "[!] unknown step: $step ($($known -join '|'))"
    exit 1
}

Set-Location $Root
$project = [Yaml]::new((Join-Path $Root 'project.cfg'))
$projectType = $project.Require('type').ToLower()
if ($projectType -notin @('service', 'package')) { throw '[!] project.cfg type must be service or package' }
$imageSteps = @('syft', 'grype', 'trivy')

if ($projectType -eq 'package' -and $step -in $imageSteps) {
    Write-Host "[+] skip $step (project type is package)"
    exit 0
}

$name = $project.Require('project')
$Http = [Http]::new([Ca]::new([Tuf]::new()))
[Vault]::new($Http).LoadEnv($name)

$steps = if ($step -eq 'all') { $All } else { @($step) }
if ($projectType -eq 'package') {
    $steps = @($steps | Where-Object { $_ -notin $imageSteps })
}
foreach ($name in $steps) {
    & pwsh -NoProfile -File (Join-Path $Root "release/steps/$name.ps1") $Env
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCg3ArpGtW3UOaS
# jAYbNKJT95iLKouzPcQbf0vtxauoRaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIHI3YSJ3
# fcmahpfhXKcM74Lq/1jMTPmOc2Kwa6xcrG1SMAsGCSqGSIb3DQEBAQSCAgAZanZb
# /CeyQaVcZaqR5op7/mmX5AIKIZwfSGMUPALLXy0K3ftY7hSvPj30kIf7ymHhacJ9
# OBuKzr8WH5ebEi4VRyAOPVXJOgSHFi+x4sXqa5Q3DPL6G1/Ef6begpUnD7JvKhQc
# 0ncNa3vSYRdMFNPKR+GQGUkOvQVIcCrpgXgEJU70MdGJydRItcaaOooPFXOazhjY
# ka50m3QCzPweRT/f3/WjkNms3YJ2cHfjjTpCw5T4WwaI7g+ddSo5tw1Sogkeaqx6
# yReHpBqFSwhje3RAXkz+FUhpua7MqvsJUt0iBJZrPPlUALEMKNxo67azDLpyMDcH
# Wv6PLSYvcRgU3utD+oCX9kQw84LOyM9N4SE2STNt92rkZWK7BOH16KM4w/F7SSZQ
# vykS3g8l5eLo69GslmtKfPDZxxD1KIgYjtxsemerCFG/ecMim4VbagWe3/72SEKX
# LC++xXsashjeZICmCceqFvDUU09wtlCzG72bD92YbLBB+4VuUar8YEOM7CNe3CDR
# edQCP0K6r5+kOcld6M43yZsbeHsyZI7I3RsS+eIhbkJtSZDP0oEd9D9/+ZlU2Dx+
# 6MdTMP6ZQuaK4B4Ze4aOVq8g3sgzwkol7MTHehNMSM+Drtke8AIRN6LUWzubLJu+
# IHnccuyuEHnLr0vVtoQVEoa+380veR2wp/usdaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
