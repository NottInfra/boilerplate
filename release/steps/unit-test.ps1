#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Tuf.ps1"
. "$PSScriptRoot/../lib/Ca.ps1"
. "$PSScriptRoot/../lib/Http.ps1"
. "$PSScriptRoot/../lib/OpenSearch.ps1"

$staging = $args[0]
if (-not $staging) { throw '[!] staging required: live|test' }

$project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = [OpenSearch]::new($settings, $project, $staging, $Http)
$os.Step('unit-test', 'started')

try {
    if (-not (Get-Command make -ErrorAction SilentlyContinue)) {
        throw '[!] make is required for unit tests'
    }
    $kind = $project.Require('type').ToLower()
    $target = if ($kind -eq 'service') { 'test-docker' } elseif ($kind -eq 'package') { 'test' } else { throw '[!] project.cfg type must be service or package' }
    Write-Host "[+] unit-test via make $target"
    & make $target
    if ($LASTEXITCODE -ne 0) { throw '[!] unit tests failed' }
    $os.Step('unit-test', 'succeeded')
}
catch {
    $os.Step('unit-test', 'failed', @{ error = $_.Exception.Message })
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCC/N+bQMeSphC/S
# fRlyEkcMhCU2wkWeIs9tKR8/0FGWhaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEILE9izo/
# TU7M2LDLaMPdZcxfASXu6en6qWUlqQRl/lfbMAsGCSqGSIb3DQEBAQSCAgCUSak4
# s2mtGxbbh+iF5toGlLuFHhMwl2x6PwLKjYltIZq/qk49Fc/zPAecqwV1Prtq7rZG
# ootv/J5wkyIL6DpovEZeEPptnfYNwrlMRT/fgoIJeHXCViYR+0xwW4w3MbXPAulj
# KmTEMdMMEj+3Jd8/YaaS/Q9lfO7eTPJgJErN5sYfRQH3fMkPMgEzYTKX23Nc3F1a
# SZA115kvNS/JRZOffSj8b/WEGdBeP0q/NlK9o9FLOpUgqEq1nkRaf9ymtAozGKla
# uatnXVCAFMVLy4Cdye/y3LYfQjvcE03arOGA4zmL2rjyp91uWGVZI94QL3XLaBte
# WePfHY5ANgcblUG9VovCMqnPikPglMdaxm3Q33YNYwRiL3hPnM7J8GBNYB5noF6M
# yfak9ko1nONrnTn0Yv+/oW4475xxztX1N6FhKoWd9aoWfSVWbnwR5ohLTcI0LMh1
# qEb+WI4H/nwJiaAPqxW4A3cbs7bPveFUG1TgjO8tjltD+uxVjV0PeHgAGq7AbTsn
# g0re5W0palFW25vhxgaqHBH6TFFK5oFIHVbf6JsuozYfgvGvz2M84JlGFUn0BOCc
# Fh+axkTj5Ll4flrnIJ5EqJtt9UesRLC/vIU4xN/zqRC29rTFpqu6BiNRPXl3idZx
# anq2LnxsLVfdGjYA912gYQsdhjj4RSMdnRThv6ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
