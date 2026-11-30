#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

$Env = 'live'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$All = @('gitleaks', 'unit-test', 'semgrep', 'sonar', 'build', 'syft', 'grype', 'trivy', 'deploy')
$env:RELEASE_PIPELINE = 'production'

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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCATk2/3L3Hl5/vv
# bf7DJC99BVptUKHjVh29Nl2XwiSXdqCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIHnauVd5
# fFQ6AUyjB61IJjp0huXWWMXLaMrUymjaMnJvMAsGCSqGSIb3DQEBAQSCAgAyqgpv
# VAruMpIeh6htLxNrpEy/vfkErnN/TcX4svqRUoESIWPnFROJy/PjsYlQRO2EcrBK
# 1Opqt+Wm5SdtzTV3XoupKirl/Y6+3Y3Mc8oV0JHixBM8PzrSsX9j6eV2K+f9Po9U
# A3Ku4s0tIWNECY7TC7WU7OLmMMWJV3OcUCpDbgTTAiWvCIV6sdaNGCZZDczGcdvW
# x5mY00OUrWW6iU4T/jp9BzcMKxEfnXR2UgoUiX66aOkm6yv/FrczhELBfKzLNE6A
# dYXQvyhfsrlvycA1AuoPAjCTPI538OPViqTPX6Kzq+3IZ+T/UC4jEAvdfJzwR7uu
# Ns6y02ZJ2nFvO4B2h56w2a//38gFEJ2BQZ4lNnL0jHkVDbvSFxcOhiH5VbnH5QqG
# zL2k2C6QLLx58l23iBHJ4LBFNj15OQSmPx6yKwrV/SgM1jf9CF++/SfzpnqSIiat
# nqYaW39Tjwhj9Tzzq2qrSf6mtxdkUm9YFze6eUPP806aswyNBIAuOaFI8LzuxQzQ
# dKt/q0ccabVQvOcrlW4Ak1tPTe8JxjQQX32z6XCiMw5xhdLdn+KD2rQ4CAfxMVyj
# 9+FQ779s3PaGY9rlwsLt4e3Ub/7gcbAcQOO0CCo5r0MeEcVdIxpElpHn3HccYX+d
# 3CZeRJO98OHS9BW5zQZpeZyUEenHCoipxBs8j6ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
