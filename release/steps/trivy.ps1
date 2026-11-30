#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/Registry.ps1"
. "$PSScriptRoot/../lib/Trivy.ps1"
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
$scanner = [Trivy]::new($settings, $release)

$os.Step('trivy', 'started')
$report = $null
$err = $null
try {
    $report = $scanner.ScanImage()
}
catch {
    $err = $_
    $candidate = $scanner.ReportFile
    if (Test-Path $candidate) { $report = $candidate }
}

if ($report -and (Test-Path $report)) {
    $dojo.ImportScan($staging, 'Trivy Scan', $report, 'trivy')
    $status = if ($err) { 'failed' } else { 'succeeded' }
    $os.Finding('trivy', $status, $scanner.FindingCount, $report)
}
if ($scanner.FindingCount -gt 0) {
    if (-not $scanner.FindingSummary -and $report -and (Test-Path $report)) {
        $scanner.FindingSummary = $scanner.SummarizeFindings($report)
    }
    $detail = if ($scanner.FindingSummary) { ": $($scanner.FindingSummary)" } else { '' }
    [AlertManager]::new($settings, $project, $Http).Alert("trivy found $($scanner.FindingCount) high or critical finding(s)$detail", 'critical', 'ReleaseAlert', $project.Require('project'))
}
if ($err) {
    $os.Step('trivy', 'failed', @{ error = $err.Exception.Message; finding_count = $scanner.FindingCount })
    throw $err
}
$os.Step('trivy', 'succeeded', @{ finding_count = $scanner.FindingCount })

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAyOe4Lq1f6Nz05
# 0LHaIrwfkqrpH6gphibKGiJoxmfe56CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIDnYm1if
# 25Ah/f0HiHl4AoTd/HZiWr9O2R3qMyOx4bT5MAsGCSqGSIb3DQEBAQSCAgAAKxyt
# 6KBJg3Jmh+hYme4lLTLq13mR4UzOI9gMQZN7jc5M3VHNbnoV2HnCxOGxec0SDwgh
# sbaGbdfLHlQNT/A+3/kQ6zqc4Rq1zQ3irrtL50I8s0j+Sm0K3dcGWdpcE/sflaaS
# gNnXTMQASLXN4qziD2728NJdA9EWSRW/1I4DRlsR1/p6N9SOuYsDndnhh3+1PPKy
# N0RJc2PaYIJ9Bfj9Z82ro3gyTgH3G1HOKDBqAVXw/rHr/qyoaGjhZQzEibL/5LV5
# U60ZPTbqdJV6Zbd31cbv5/gLM2TELLh153jXN8IQue98LgcCTlEhmU/2gCU1da7f
# fpevhsA+Sg2G87jNSEVJrD+abIEjwFYGZj/c+P8Uq6lO/3fU3VmjV6U552810cWn
# egFto0LZrqkl15isD9kxwPoS7pCjpa49FeY6qALNQ/uKyfpp63ozRWwtRoHwovg+
# 45vryAhqEjOuiuMDAaEN0gAhGo0DjBG2nrCHeBqe1XvlhzKou3YcQTVwn5KMvg2h
# OoVti3n9+9tuA7I6y7d4e4VDN+EnFrApSQU0BhwisptSLC9OWSiCrLMIVjpat/Lv
# rZVPjPLQLunrr7u5xjyejDPVoZxudVmDiCTj+FLflMxCkUXhZLH76CkSaSzVvdQk
# dtl0QAYa8uvZdJyOp5AnwEL7opY6RTs4UBVVAaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
