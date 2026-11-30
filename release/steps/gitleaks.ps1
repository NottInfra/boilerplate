#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/Gitleaks.ps1"
. "$PSScriptRoot/../lib/DefectDojo.ps1"
. "$PSScriptRoot/../lib/OpenSearch.ps1"
. "$PSScriptRoot/../lib/AlertManager.ps1"

$staging = $args[0]
if (-not $staging) { throw '[!] staging required: live|test' }

$project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = [OpenSearch]::new($settings, $project, $staging, $Http)
$dojo = [DefectDojo]::new($settings, $project, $Http)
$scanner = [Gitleaks]::new($settings)

$os.Step('gitleaks', 'started')
$report = $null
$err = $null
try {
    $report = $scanner.Scan()
}
catch {
    $err = $_
    $candidate = $scanner.ReportFile
    if (Test-Path $candidate) { $report = $candidate }
}

if ($report -and (Test-Path $report)) {
    $dojo.ImportScan($staging, 'Gitleaks Scan', $report, 'gitleaks')
    $status = if ($err) { 'failed' } else { 'succeeded' }
    $os.Finding('gitleaks', $status, $scanner.FindingCount, $report)
}
if ($scanner.FindingCount -gt 0) {
    if (-not $scanner.FindingSummary -and $report -and (Test-Path $report)) {
        $scanner.FindingSummary = $scanner.SummarizeFindings($report)
    }
    $detail = if ($scanner.FindingSummary) { ": $($scanner.FindingSummary)" } else { '' }
    [AlertManager]::new($settings, $project, $Http).Alert("gitleaks found $($scanner.FindingCount) finding(s)$detail", 'critical', 'ReleaseAlert', $project.Require('project'))
}
if ($err) {
    $os.Step('gitleaks', 'failed', @{ error = $err.Exception.Message; finding_count = $scanner.FindingCount })
    throw $err
}
$os.Step('gitleaks', 'succeeded', @{ finding_count = $scanner.FindingCount })

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAPY342LMDdZI8Q
# yRxZeEvonkrqFBPdr2TgVGcGEm7iJ6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIMGDTPkW
# +upPdjD2cDoHcevn85IlQY+u4V7oezlAsKGxMAsGCSqGSIb3DQEBAQSCAgCc2/qB
# M8ofuuTHN9U4E6fxR/OiohlIlh0WrYHfOax8ERU486AhF5Xn95FJqJtXRhKHCAmF
# jJAtqgsXQqNEK61Eb7tHbQSoLaWMRczQufXOtcuQ/2Wu901nCv+ulQbKlX/nwHVE
# BM6Jqmrj74goQaDvlZn7TWsQKite4LrPGKedo5NEHRezL7PNhe7cF4So3kXP/UUI
# JvZ6wWQ4Uq33UJSxXK3J2RzcjoxcZogffEj9wxr6+vKNNdIaz+PLORpD6/V9us2D
# ujmlRf2WJZuSqY6jZyoV+8cq8yqslok0vBy+6b6Kn7rNYDx6lurcOGzjSFgzvhTB
# v0Z6VIijCIbOxqqEPAh9LqbyQtwHa7JIjIJ25K1e5Fc1GXPpzQEoBveB8QXRwnDI
# CfgB6lgNat9p9JJou58zDoDpGSLGiXWbU1Z2WB8g3ENHvw2aWnbahYIMqUuuYqkJ
# fA7PpWCAHEaZcDrvmgIgqoRatYBZviko61FI4mgJNam8f7VrPNTR6j3ywSgtoC9V
# 8nTCvCz1dOgD124B+BeCuGnXIbV/CxOoccOiKrx+3UUUJepm/HhX/M2/hBdRdiZe
# Mlyi4S1qeEFHUSm7Ft9yTpSWIPnhHguSd3tkhLeNjG9o8dvaaUkh0C0+C5I3d5tk
# mm776q3rvkX5Uyg2Ur0DxmhRndXcETA822snKKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
