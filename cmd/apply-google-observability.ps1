#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/Google.ps1"
. "$PSScriptRoot/lib/GA4.ps1"
. "$PSScriptRoot/lib/SearchConsole.ps1"
. "$PSScriptRoot/lib/Spaceship.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-google-observability', 'started')

    $domains = @($Project.Get('public.domains')) | ForEach-Object { [string]$_ } | Where-Object { $_ -and $_ -notmatch '^\{' }
    if (-not $domains -or $domains.Count -eq 0) {
        throw '[!] public.domains required in project.cfg (real domain names, not placeholders)'
    }

    Write-Host "[+] Google observability (project=$($Project.Require('project')), domains=$($domains -join ', '), envfile=$($Env.LoadedFile))"

    $google = [Google]::new($Env, $Settings)
    $ga4 = [GA4]::new($Project, $google)
    $measurementIds = $ga4.EnsureDomains($domains)

    Write-Host ''
    $keys = @($measurementIds.Keys)
    if ($keys.Count -eq 1) {
        $mid = [string]$measurementIds[$keys[0]]
        Write-Host "[i] Add this to $($Env.LoadedFile):"
        Write-Host "    GA4_MEASUREMENT_ID=$mid"
    }
    else {
        Write-Host "[i] Add these to $($Env.LoadedFile):"
        foreach ($domain in $keys) {
            $slug = ($domain -replace '[^a-zA-Z0-9]', '_').ToUpper()
            Write-Host "    GA4_MEASUREMENT_ID_$slug=$($measurementIds[$domain])"
        }
    }

    $sc = [SearchConsole]::new($Project, $google)
    $dnsTxt = $sc.GetDnsTxtTokens($domains)
    Write-Host ''
    Write-Host '[i] Add these TXT records to project.cfg under public.dns.sites:'
    foreach ($domain in @($dnsTxt.Keys)) {
        Write-Host "    $domain`:"
        Write-Host '      TXT:'
        Write-Host "        '@': $($dnsTxt[$domain])"
    }

    [Spaceship]::new($Env, $Project).Apply($dnsTxt)
    $sc.EnsureDomains($domains)

    Write-Host '[+] Done — google observability'
    $os.Step('apply-google-observability', 'succeeded')
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-google-observability', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-google-observability', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAdai3XovXlxPJT
# K9g7tRjcgEh6O4givR9WPAsAB4vx1qCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIPCTOJzW
# Xw2S/5jvCOC8YPLM25QmNH9UdtHhpbonIfJmMAsGCSqGSIb3DQEBAQSCAgBzQIFA
# Cspu2QJHp4YcrnlPHz1QO43wuk6CVvSGFFlLtLpKYU6sSIMog9BOOq9YaPQnHzH+
# DTP/ejwnFz2Z6otBfhSBZiUD1J051HypNesm5V4/CnOuq/rXxnRgH1HWVbB5EUng
# 3mUjWtoY+IRpVaWtwtSddM2KMmJxSroJfogbCaScYfqCzT9Ew79T/zlgGlIqX11X
# l1JzqgVPjFjPsfbCsEfVC4r43KCu8VV3uDdOwOPLxYAdw0RNRojo/kvBXsvKh+M6
# DxkIOd6hDZFsRtGND3x0A7LwBFq6wbeYBEn39xdeBQVJsWiAo8NgkO2s1p2jmNRN
# 09Gn7YkBoRGzn+vEeG4DBroD7d6mrP1G99M4aDww2oL9EfGMv4mBU+lGfnwr+p4g
# lmHGxQi0miq9rS5bMju/OnsbGdXSJP3imuZQGeu1HI2K4famXBsxObqyyCIDC3ta
# lDCaeVA3O8scl0fFR3q4GZ2BuQeRbEM349l9gfwjicXcILP/Lzt75jS+5ER3ZHs8
# VWU+i2coZuCXAbpmxrj4zdGMlgHUx4KPqG2u2QqcAWvdrkUzSTAo4zYwG7ffElO1
# cAXYRn5eUSvrFRokJzmv1fhU+55tCZOAOPZbY2R4ynX8Ig932g4j7o4JHL84b5gd
# ohcrhYYgKNTBG/BRs9vWKuEqkCJWz1QJ4TNN0KErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
