#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/Registry.ps1"
. "$PSScriptRoot/../lib/Syft.ps1"
. "$PSScriptRoot/../lib/DefectDojo.ps1"
. "$PSScriptRoot/../lib/OpenSearch.ps1"
. "$PSScriptRoot/../lib/AlertManager.ps1"

$staging = $args[0]
if (-not $staging) { throw '[!] staging required: live|test' }

$project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$release = [Registry]::new($settings, $project, $staging, $Http)
$os = [OpenSearch]::new($settings, $project, $staging, $Http)
$dojo = [DefectDojo]::new($settings, $project, $Http)
$scanner = [Syft]::new($settings, $release)

$os.Step('syft', 'started')
$report = $null
$err = $null
try {
    $report = $scanner.ScanImage()
    $dojo.ImportScan($staging, 'CycloneDX Scan', $report, 'syft')
    $os.Finding('syft', 'succeeded', $scanner.FindingCount, $report)
    if ($scanner.FindingCount -gt 0) {
        $detail = if ($scanner.FindingSummary) { ": $($scanner.FindingSummary)" } else { '' }
        [AlertManager]::new($settings, $project, $Http).Alert("syft found $($scanner.FindingCount) finding(s)$detail", 'warning', 'ReleaseAlert', $project.Require('project'))
    }
    $os.Step('syft', 'succeeded')
}
catch {
    $err = $_
    $candidate = $scanner.ReportFile
    if (Test-Path $candidate) {
        $report = $candidate
        $dojo.ImportScan($staging, 'CycloneDX Scan', $report, 'syft')
        $os.Finding('syft', 'failed', $scanner.FindingCount, $report)
        if ($scanner.FindingCount -gt 0) {
            if (-not $scanner.FindingSummary) {
                $scanner.FindingSummary = $scanner.SummarizeFindings($report)
            }
            $detail = if ($scanner.FindingSummary) { ": $($scanner.FindingSummary)" } else { '' }
            [AlertManager]::new($settings, $project, $Http).Alert("syft found $($scanner.FindingCount) finding(s)$detail", 'warning', 'ReleaseAlert', $project.Require('project'))
        }
    }
    $os.Step('syft', 'failed', @{ error = $err.Exception.Message })
    throw $err
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAkMnvg/BiDlQMR
# 9k18EFfwDNcaSJ3H6hB92ODY1KzUuaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIDQqS0YN
# hUEEdbMvH5NiXlWA175rDGE6TOjfD8uk2S/BMAsGCSqGSIb3DQEBAQSCAgAxysqP
# C3xgC4AtzC3cPIfWFxkrKDKt63236QuXmi4DbZu6DDK79v65aZ10ZYkHQfFZYEWK
# Lj86/zU6WpvUnXZCQzZhylyTwqSAX5t6ed/cqT9kU3HYBzMyJzPfOCqptsAoe9wV
# oKyQ+zbbyjfzaZRyPjiyyFCpmNyCSwu6neE52I2pak3cP5mO4ZeDI5npiG1W6jHg
# XUKzjUoagYnA1wUScjdRIgktAEwGbIOf2F/nwd7bdHr1fNtNyppP7K9w/Q6cnjku
# Cp801DASBi0sXKMUVU3HQ8yKFnqwvEgwAjkRCG/QqWNUZ0Q+Z7EgTy7rO/oM1P4C
# kyZNfY+7sfvE3d4VOSGVe52QFD/bCav9b4aDVcmTPYaBN4qsgExpHpmgGamJPhQO
# J7Zt6tcvyshwjWrCP4qPBF/NdmMvvlk/rTaGXg8q9G64uwhPtr0MFU1WLtpat4fY
# gFk8SlITGtjf985JDvVTo8tfAlEnJ7MsP2N+HguapxBFDaBkMrPy+hfKtIljHuVH
# mQNRjqqlWXe1sfokPQ9iQqV+sOPu79q5wQC42a/4HkWiRQg//MTJCO+V0CbSVAdh
# tsm2gMH9Q5C5lUNflf4KgDAl7ixWTnoSjtqK7c0qO9bHvOK3jIY6HstSOzZkAnS+
# Fp9ApHRfOM0VI/X1Z8UzZcSG3BgXE0B5fc2W66ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
