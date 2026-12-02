#!/usr/bin/env pwsh
# Push contracts/licenses/*.yml to licensing-svc (Keycloak-protected POST /v1/policies).
# Usage: ./cmd/apply-licenses.ps1
# Browser login for a Bearer token; licensing-svc enforces operator auth/roles server-side.
# Redirect URI: settings.cfg LOCAL.KEYCLOAK.OAUTH_REDIRECT_URL (must be allowed on the Keycloak client).
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/Keycloak.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-licenses', 'started')

    $licensesDir = Join-Path (Get-Location) 'contracts/licenses'
    if (-not (Test-Path $licensesDir)) {
        throw "[!] missing $licensesDir"
    }
    $files = @(Get-ChildItem -Path $licensesDir -File | Where-Object {
            $_.Extension -in @('.yml', '.yaml')
        } | Sort-Object Name)
    if ($files.Count -eq 0) {
        throw "[!] no license YAML files in $licensesDir"
    }

    $licensingUrl = $Env.Get('LICENSING_SVC_URL')
    if ([string]::IsNullOrWhiteSpace($licensingUrl)) {
        $licensingUrl = 'https://licensing.nottinfra.co.uk'
    }
    $licensingUrl = $licensingUrl.TrimEnd('/')

    $kc = [Keycloak]::new($Env, $Settings)
    Write-Host "[+] Authenticating via browser against $($kc.RealmBase()) (redirect $($kc.RedirectUri))"
    $token = $kc.BrowserToken()

    $pushed = 0
    foreach ($file in $files) {
        $body = Get-Content -Raw -Path $file.FullName
        $uri = "$licensingUrl/v1/policies"
        Write-Host "[+] Pushing $($file.Name) → $uri"
        try {
            $resp = Invoke-RestMethod -Method Post -Uri $uri -Headers @{
                Authorization  = "Bearer $token"
                'Content-Type' = 'application/yaml'
                Accept         = 'application/json'
            } -Body $body
        }
        catch {
            $detail = $_.Exception.Message
            if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
                $detail = $_.ErrorDetails.Message
            }
            throw "[!] failed to push $($file.Name): $detail"
        }
        $id = $resp.id
        if (-not $id) { $id = $resp.policy_id }
        $ver = $resp.version
        if (-not $ver) { $ver = $resp.policy_version }
        Write-Host "    ok id=$id version=$ver change=$($resp.change_type)"
        $pushed++
    }

    Write-Host "[+] Done — applied $pushed license file(s)"
    $os.Step('apply-licenses', 'succeeded', @{ count = $pushed })
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-licenses', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-licenses', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCC9ht5+h/lbc/7P
# OqLO8pI8Er+NndDv53hHIsBcAGv+zaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIJpVswDm
# 8w/GhReGwvefLOtSNd54L0KgCbO3dCB9Jo9EMAsGCSqGSIb3DQEBAQSCAgB46enG
# SScJp69+JYtrTjcLBa6Eh0QZ800jCvJ8DV3JOf/RPLcfJ3BoaReSFPlor8YpWEgB
# VCSXrN+9CFys7UXL1GOpcqi2cV7GaWSsUPdqahuDSVmu8cK6D45VIR1R+Ft7gIWU
# pXObbjZ7fGr2vBfqsQfUkVbAhs2N6US7PiOh64nTRDmuYDWUO0Xzr5dCJWHk5yjQ
# xKt1yTTaljhN+LtcuNmZ0Mj0q6yzLbndljvvYu1+JEW20WmibCHmhA7yqrlWGze7
# pOORYZ7/7R7IG2fpphjJap7vSqZYPt0lyuTxK1RmtgayU1Z0fl3xnnlmE975Qr5j
# uxUJM/iX/leeL+JUvJ9zyb7gzV3pkWts8C7PNJZbrUxhfOeiGdZapO+Z/ZrSPSBY
# sVnBt/M/CVybjgWnvQXIa+3X54Zfwuw/fUC6M8Vc7ytLKR9ghove4fcKueghYAxi
# vU3hQNNcAi83fz0fTpWjqpiMBo3hfcYliLBeMtQbgETSAQwYiOVKQbvcC9xbnzvv
# v9l0WiR3N6WmobYFRbtth+/u5c8kY5Q3oGjmr61AQ3898nupZGClBOJA3K8xRGJl
# Pq0pcSiTCVk25ZWvIBLHRkNfgrDB/VF20WQ4g+JHiv3pjbBWTGv5/7iFRVpBkG42
# JcmZzi1PJigtom8TJsfedTGh8/kdQRMnTjaB7qErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
