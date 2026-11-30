#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Gitleaks.ps1"
. "$PSScriptRoot/../lib/DefectDojo.ps1"
. "$PSScriptRoot/../lib/OpenSearch.ps1"
. "$PSScriptRoot/../lib/AlertManager.ps1"

$staging = $args[0]
if (-not $staging) { throw '[!] staging required: live|test' }

$project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
$os = [OpenSearch]::new($settings, $project, $staging)
$dojo = [DefectDojo]::new($settings, $project)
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
    [AlertManager]::new($settings, $project).Alert("gitleaks found $($scanner.FindingCount) finding(s)$detail", 'critical', 'ReleaseAlert', $project.Require('project'))
}
if ($err) {
    $os.Step('gitleaks', 'failed', @{ error = $err.Exception.Message; finding_count = $scanner.FindingCount })
    throw $err
}
$os.Step('gitleaks', 'succeeded', @{ finding_count = $scanner.FindingCount })

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDLM2ZD1hdoLeU1
# 82mmCjdpEuUyc//tcY1MClEZImkb8qCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIBPNOYPc
# gYjsUiVAA9cOz+lR+nLx3XoDjLVDEwSXnBS2MAsGCSqGSIb3DQEBAQSCAgAFazIP
# hGRRQ10exYERJmxiQnKabxMk+Z8+buzELAS4kmXrFiW6hMPCmKGVw7PFL397HxWF
# cRDLtXTkef5ySsVfJhQsgC6mgBVzsYytTGTF6Q55DzQgUc2NTeavtIEL3VNw+idP
# hiP768tFFa0Z3HB5JZ+CLQz1+XHKJy4RakXeZ90G9zkZHjhLYRhqP8f4sqPzrpLL
# n3nmHhthDBlmUxJ18Gr3NcLTAikPbumrwYPvSUQHTS1XHfetLMrWCtQwoZM0uPHJ
# KilbG2cZPRDDbMdUkt1uno+V2NZxJ8/hJNyFb+6F3KtY0Th45aiaYXW9vYDse2RD
# tGRDWgVQjw60ApVmNv+Ir+T1FcpBjeMAifVDX0hYDR3sGFd5ko+2PraylAb74U4t
# APgbtAENIHey8PgUp8BGrgyfoCVXKYl2CI1Yrb6WoU6+qTX4lynromTP9lyizlga
# L/eWPZNeuUXKEmjvtEifszTmisKcDzSck7PwfgeyNSAo8kxyZ13OjRn10Z4hfJou
# g7jo2sU0i/nGQN8UiHKCcDWK2rORHiICLx6G/vfQW/RM8Pkok0JwYpLYrtt4bIc6
# Js3WvcNGvpT+vm6YhIdFzVqDA/hqbt4gglNKsvzKGMUAZUI+sJEx4pFatEPxzj2S
# b/5zloyvQmzQKljrFfFSIsoFbTVZP23Ov65IRaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
