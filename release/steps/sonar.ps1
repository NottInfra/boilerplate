#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/Sonar.ps1"
. "$PSScriptRoot/../lib/OpenSearch.ps1"
. "$PSScriptRoot/../lib/AlertManager.ps1"

$staging = $args[0]
if (-not $staging) { throw '[!] staging required: live|test' }

$project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = [OpenSearch]::new($settings, $project, $staging, $Http)
$os.Step('sonar', 'started')

$sonar = [Sonar]::new($settings, $project, $staging, $Http)
$err = $null
try {
    $sonar.Scan()
}
catch {
    $err = $_
}
if ($sonar.FindingCount -gt 0) {
    $summary = if ($sonar.FindingSummary) {
        "sonar found $($sonar.FindingCount) finding(s): $($sonar.FindingSummary)"
    }
    else {
        "sonar found $($sonar.FindingCount) finding(s)"
    }
    [AlertManager]::new($settings, $project, $Http).Alert($summary, 'warning', 'ReleaseAlert', $project.Require('project'))
}
if ($err) {
    $os.Step('sonar', 'failed', @{ error = $err.Exception.Message; finding_count = $sonar.FindingCount })
    throw $err
}
$os.Step('sonar', 'succeeded')

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAyOcpNIUqQjC/C
# YyhHuU/gIw4CNr/J+hyorkP5PuPC9aCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIEcvaQwC
# dmDpy9GJqhaNIdNkkl2N6JPetNJ532oXUq5cMAsGCSqGSIb3DQEBAQSCAgAmYbdA
# t/jsH/4CZDsBNck8PFHmVvOFQqZwPxRgDKn5qFTmmVFNlu9WBC73R70iGWzEwZqm
# 7CSjl8mfSr0YM/FlyG/wFCSK4Wp9fBKhrY4IW/A99peBCCjT0pO1mq3XHbyEGp7X
# A9OUQ2b2YIyFLVqBbXkdiHm65ULG7hfCTITFMoa2FPlNBk5AG2H+4SHDYSYTbqE2
# TiLB8xoS8PQUkOINUk8YpRZftMZcdV3P7MzilCPSasLIAUYW4QyWhRE/eL/BjXTF
# RuivGKEawtWXejJAQm9zMsQpMNvno0KAhpwgir5k5Y+RI7zgMRM/Wmkuw4ygnau2
# 304/ncwdTHYmSosFdaT6VglmR0xRsFNJeP9rWeU+/gnfqWEFe/eU5Wi+gjQfhpRL
# rWtZUITtFhzaB2GBgNrSUtlYmbWhZs1SkH0YhDfIjZsa6aAKsWjaL788l+nOBPDT
# cW2JmUy9L6sfZPV3m2umcc+9favUdnc8QoTdfHHT/XJdLQ2N762Y9ebziVC4YXXN
# jsr7wgU8M6MoO7BuLdzhdNus4WUoGoRc1132oXCsaM+sTga4QdJCa6t6PcoxNTD3
# VS8Xh+UNl7xB3TUglQxd3gQUdA7MKAF1TbJbTpXTGS4L0gV9sJ7hZ14nZBhj6whD
# LtP3Ag9F6eW5EgBt6rz8OqbWtkY6HrMHH2AGt6ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
