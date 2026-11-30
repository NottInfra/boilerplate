#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/Grype.ps1"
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
$scanner = [Grype]::new($settings)

$os.Step('grype', 'started')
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
    $dojo.ImportScan($staging, 'Anchore Grype', $report, 'grype')
    $status = if ($err) { 'failed' } else { 'succeeded' }
    $os.Finding('grype', $status, $scanner.FindingCount, $report)
}
if ($scanner.FindingCount -gt 0) {
    $severity = 'warning'
    if ($report -and (Test-Path $report)) {
        $doc = Get-Content $report -Raw | ConvertFrom-Json
        foreach ($match in @($doc.matches)) {
            if ([string]$match.vulnerability.severity -match '^(?i)(critical|high)$') { $severity = 'critical'; break }
        }
        if (-not $scanner.FindingSummary) {
            $scanner.FindingSummary = $scanner.SummarizeFindings($report)
        }
    }
    $detail = if ($scanner.FindingSummary) { ": $($scanner.FindingSummary)" } else { '' }
    [AlertManager]::new($settings, $project, $Http).Alert("grype found $($scanner.FindingCount) finding(s)$detail", $severity, 'ReleaseAlert', $project.Require('project'))
}
if ($err) {
    $os.Step('grype', 'failed', @{ error = $err.Exception.Message; finding_count = $scanner.FindingCount })
    throw $err
}
$os.Step('grype', 'succeeded', @{ finding_count = $scanner.FindingCount })

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDG1FAkqa8M9JHB
# OIrm3YG9Nj1ypR+MdqS0BSaXTXska6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIKyqbpmV
# W36Ay7volnLT4ouY9JcklmuT4WXk69pUMQHcMAsGCSqGSIb3DQEBAQSCAgBJBkaz
# SS+mcOYkAFjEmiKfxvroQ+SQFae/xlspC89qHnflrPh9ToVfZdu5MapcdNntHIRT
# FDU9TRXvYslWqUIeAo6EG97/Z9gFycDgZCNGKcMz7jZPvPcz0LA/lyCkgwRMc/jO
# JsHX0c7F9Q0wbEZFBogSmnpvuuzvxuM79cRNE5TXBXF/IC4T/lX5mPV2fkZeM7uM
# gsqrRX97RVlEiWKLBAhL4/3NCQZpTs0t0XPEjibUgP0+GLvTycMFSkhE5I+TzxZc
# JLcvEklYMsRhS4ZBvMToTBg9AgIXJR3ZzdXSNxJv6YZw/1YIi7VM9/LLaH7oguuA
# aXaYK3iQC4s/Ep+2A3LLJNkffAwIZDAYs93fG98YRJoXIWcZ7+148ofhOadAOLZu
# bgnZHKQOjzmdSdOp/WgEM4sZKzZQgntyIw1MwK3+L0/LDBDK2aEgbj6fx9UgqU4X
# +eOZVRyidNwillRUeTHnzbbqYmLSLbP3XkSKFe4oxBHokOCNRSjAEq1tduDqyzEK
# vVMik3SIFr6qmR6i0Bg7Eu7i0N6ouft8Gw9y+tK/I0xki5zVYnpSO9KmVN58A0F1
# WYa01xZXRJPz9JlrFkiAm8YYouhz2Xp3XViMRLAqi1gn7uN5JcQ86FnWn9sUy5Le
# w9YAvQ7+DwMY8q3NH7UqmcbBh6AThEvx41xRWqErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
