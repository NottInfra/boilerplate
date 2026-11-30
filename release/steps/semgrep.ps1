#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/Semgrep.ps1"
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
$scanner = [Semgrep]::new($settings)

$os.Step('semgrep', 'started')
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
    $dojo.ImportScan($staging, 'Semgrep JSON Report', $report, 'semgrep')
    $status = if ($err) { 'failed' } else { 'succeeded' }
    $os.Finding('semgrep', $status, $scanner.FindingCount, $report)
}
if ($scanner.FindingCount -gt 0) {
    if (-not $scanner.FindingSummary -and $report -and (Test-Path $report)) {
        $scanner.FindingSummary = $scanner.SummarizeFindings($report)
    }
    $detail = if ($scanner.FindingSummary) { ": $($scanner.FindingSummary)" } else { '' }
    [AlertManager]::new($settings, $project, $Http).Alert("semgrep found $($scanner.FindingCount) finding(s)$detail", 'warning', 'ReleaseAlert', $project.Require('project'))
}
if ($err) {
    $os.Step('semgrep', 'failed', @{ error = $err.Exception.Message; finding_count = $scanner.FindingCount })
    throw $err
}
$os.Step('semgrep', 'succeeded', @{ finding_count = $scanner.FindingCount })

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDDAvyQWrmWZPp2
# HiwrzPvFK6oUwQ02THtYQMRfUD91iKCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIIRmS5Qr
# h4cMEOTTIaFUDq4PvowMqAjUXKRFl+Cff8WMMAsGCSqGSIb3DQEBAQSCAgBjiSKN
# BBXyJBi+uzuKsVx3lxlpx6jK/Fk4TfhGgRY+ebMiWq6fWFxb9P/1O8zXOPBIijAr
# 84lCE+mjGsqSB4BxLiQ0M/vi6eNajYCRhEYv84HhVn+pEJ5rM+bu20EAfkzLe/t6
# isEAOrExE21N03g3AEfYf2PY7lkWT9xs42hUdTZtZmf3I9+UK9lSjSp91XHQHICn
# /xNy6mFpphvXOP6EXd+0ybbXud2oXNfaPloMyyiw2mb3XKlooU1zF7xN6wEI7ISv
# vbcJ8rhLVoMFsyZv63Be8YMA4MW38O+MOO91TWxh38WbIRmeZRZqrWj1lFw+UhA0
# Y1uJcWmkbLU1Hqac5hfEyNjq8tWT3lu4L0+2vBCsrlUHRPtT0qZSE/ym9ZGHFbtP
# 5jiofC3+R2+XTdvq0mukxaKptxPF1eFM3h92+8mJAp3CJyJZ1/5K+qbaPNK8oC5g
# gan0QiJjDI2Z420sYmYpupw+6BvA6rW9v+4OCOD/8lJAOpr99fYtnFGfkDNDSg2s
# u3LZ5u/RFjsvMpADpdUqxXWrExUxFexEQGn3MZxO1faJb8u45cKXKAffsiN+F9zz
# LMp5pulDW+hOK2TcVuC/6aXuMatzjorJau4Z1sX2wiOF+Q47Lx9azf2p9o4Dwa3D
# QUCdKjvReJa30klAXAxkA47SmNNiUhuGY4C9JaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
