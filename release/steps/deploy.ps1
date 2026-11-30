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
$os.Step('deploy', 'started')

try {
    $kind = $project.Require('type').ToLower()
    if ($kind -eq 'service') { $registry.DeployContainer() }
    elseif ($kind -eq 'package') { $registry.DeployBinary() }
    else { throw '[!] project.cfg type must be service or package' }
    $os.Step('deploy', 'succeeded')
}
catch {
    $os.Step('deploy', 'failed', @{ error = $_.Exception.Message })
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCB9tsAUJjEzksct
# 8iFXXObys38mgwlmxhnd0u38BsMzG6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIEAKx53N
# PgMoShCp/agEtQNqjK8+KmmX444DQ8brBdlAMAsGCSqGSIb3DQEBAQSCAgCJeZHH
# zqsCj2ua2M4FwZbi2Hlxak5Exbj3pSutdxMh0QGB4KVfSiIpnayj4/gBoDlQyvR7
# t1wfm4OhCyFY0/3/QlqrgaUes9XGHcp1R/vQpgB+jNEBg+iSZnFX4BoaaGqQsqok
# lNvplFKECiqvOKUvudekvnzWmBhkTJ054/SbOKkxehNB+b3Qrfd2MjS9Nb+3ioA3
# cv2ma6OJ6M2/5nTP6tD/3M2kATyDQmpQm6pSyFU+md4NmBFC1PhGPXNfBvhI174e
# LYwoKCGFt0NQk1/UcFu7RloLjZC3lok3mHvJT6qgLxXBx4MbLYR0XDS+FQGmoMRb
# DdteXtaFbJPRLXk8VUb5NBl4Samhk/AxHZ4jNqgNoytLN76zrZj8VWA1GrY9i77+
# Jj+KUCEnKNxGlBbOjcSo4UyRhcJa3ri/uKUUB6BfpSfDnwkutbm6XVam0Y7n0C3E
# u6/EbC4FwvLxWFCJccCba6RnYP+WvsexXVEvhFXo35hHfqxzSQVKpUoRmnaNCLvF
# 2GiVZ5Wp2K4auGdeqIITiu4PgYqf02rZIOUOXkcJkLxQ5DzqMhhgj11HTfZs++lZ
# IVr/B4knWPRvtR8pnZOkTaiUIfkhW9FwA1zbtdeEo90MjsbG+CFqDJVNV36oq32f
# AQQTDuIo8PFnnLNek2p9TqZ5+A16TkFsNaANyaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
