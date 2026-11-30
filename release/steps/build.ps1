#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/Registry.ps1"
. "$PSScriptRoot/../lib/OpenSearch.ps1"

$staging = $args[0]
if (-not $staging) { throw '[!] staging required: live|test' }

$project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$registry = [Registry]::new($settings, $project, $staging, $Http)
$os = [OpenSearch]::new($settings, $project, $staging, $Http)
$os.Step('build', 'started')

try {
    $artifactDir = if ($env:ARTIFACT_DIR) {
        (New-Item -ItemType Directory -Path $env:ARTIFACT_DIR -Force).FullName
    }
    else {
        (Get-Location).Path
    }

    $sha = if ($env:GITHUB_SHA) { $env:GITHUB_SHA } elseif ($env:CI_COMMIT_SHA) { $env:CI_COMMIT_SHA } else { '' }
    $kind = $project.Require('type').ToLower()
    if ($kind -eq 'service') {
        $registry.BuildContainer()
        $registry.PushContainer()
    }
    elseif ($kind -eq 'package') {
        $registry.BuildBinary()
        $registry.PublishBinary()
    }
    else {
        throw '[!] project.cfg type must be service or package'
    }

    $artifact = [ordered]@{
        type = $kind
        commit = $sha
        staging = $staging
        createdAt = (Get-Date).ToUniversalTime().ToString('o')
    }
    if ($kind -eq 'service') {
        $artifact.image = $registry.Image
        $artifact.targetImage = $registry.TargetImage
    }
    $artifact | ConvertTo-Json -Depth 3 | Set-Content -Path (Join-Path $artifactDir 'build-artifact.json') -Encoding utf8

    $os.Step('build', 'succeeded')
}
catch {
    $os.Step('build', 'failed', @{ error = $_.Exception.Message })
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAu/4DZ5xbbdPKm
# cjkpzS7WLoQkFMv4X/coQgFhxi0r66CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIGgWZfPT
# nTc3p21nhLNzsCwlUQ3sAEjGoNvjgkoL5MKUMAsGCSqGSIb3DQEBAQSCAgAsR5Vv
# CO0ls+YXzMCrXfgTKXK/1ixjk6UMRKXGBniIBJqEVyYiD0KWmwyNi/1EjjKAD2VT
# FM+6Z0O0Pgx+EzGhwBgeXipSs81n8IW521RkGTuGKgkZGWurnhBf9uowa9m5+0Q2
# ZqS4d49RYBRSNh6EMr4vwL3JSaj4J33Tzq0V+5a0wQzug1WKskMo3wbcTE7c2Msg
# fLR6kcn2Oy13uMxS9KcqUMJwHIZEQG6UAul/MJ3vs84kXOBpZA8TtIjzJ1Tk6S42
# Nn815n6avNZMwGQb5tNDNURqbELPYC5hd8aYQ/povlZiMAZ3CIjxnICcPukCxlcK
# ya/3p/smUrJL6tDNVSHf+D6qbCala+fntay4vYqMzh1sD3bx3vmIYiJJqf2kKDBu
# ajzhVTcSRQOHQGWEhHpDylfbeBnt0g+F1zo7pcWBM6yZlvZo+w7qQHe1Y8yqSYkt
# Phd9O66uia1V5j4EEITDbKukAG+23WaVO2zpy+kZgZWNbcFxFabbReYsWeL4oFyd
# 4ruGS6Cc9Pn3GKaQIGlmLxU4uuv2j2pWGfCVV2HvnXX/I174U2BJckaI2wmClcgN
# 3msyNJIxM4kLmDieu4m6pmLOSMoIBesbQxIDs5U6wRSy7WSrtbqx3EZetV/2t6PA
# +Xr0cIn+qbPSAejoMkFl6420nrJWBOPgsKjYYaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
