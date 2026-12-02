#!/usr/bin/env pwsh
# Push contracts/synthetics/*.yml to uptime-svc (Keycloak-protected POST /v1/contracts).
# Usage: ./cmd/apply-synthetic-sla.ps1
# Injects public.domains from project.cfg into each contract (domains are not authored in YAML).
# Browser login for a Bearer token; uptime-svc enforces operator auth/roles server-side.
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
    $os.Step('apply-synthetic-sla', 'started')

    $contractsDir = Join-Path (Get-Location) 'contracts/synthetics'
    if (-not (Test-Path $contractsDir)) {
        throw "[!] missing $contractsDir"
    }
    $files = @(Get-ChildItem -Path $contractsDir -File | Where-Object {
            $_.Extension -in @('.yml', '.yaml')
        } | Sort-Object Name)
    if ($files.Count -eq 0) {
        throw "[!] no synthetic SLA YAML files in $contractsDir"
    }

    $domains = @($Project.Get('public.domains')) |
        ForEach-Object { [string]$_ } |
        Where-Object { $_ -and $_ -notmatch '^\{' } |
        ForEach-Object { $_.Trim().TrimEnd('.') } |
        Where-Object { $_ }
    if (-not $domains -or $domains.Count -eq 0) {
        throw '[!] public.domains required in project.cfg (real domain names, not placeholders)'
    }
    $domainsYaml = (@($domains | ForEach-Object { "  - `"$_`"" }) -join "`n")

    $uptimeUrl = $Env.Get('UPTIME_SVC_URL')
    if ([string]::IsNullOrWhiteSpace($uptimeUrl)) {
        $uptimeUrl = 'https://uptime.nottinfra.co.uk'
    }
    $uptimeUrl = $uptimeUrl.TrimEnd('/')

    $kc = [Keycloak]::new($Env, $Settings)
    Write-Host "[+] Authenticating via browser against $($kc.RealmBase()) (redirect $($kc.RedirectUri))"
    $token = $kc.BrowserToken()

    $pushed = 0
    foreach ($file in $files) {
        $raw = (Get-Content -Raw -Path $file.FullName).TrimEnd()
        # Strip any author-supplied domains block; project.cfg is the source of truth.
        $raw = [regex]::Replace($raw, '(?ms)^\s*domains\s*:.*?(?=^\S|\z)', '').TrimEnd()
        $body = "$raw`n`ndomains:`n$domainsYaml`n"
        $uri = "$uptimeUrl/v1/contracts"
        Write-Host "[+] Pushing $($file.Name) → $uri (domains=$($domains -join ', '))"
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
        if (-not $id) { $id = $resp.contract_id }
        $ver = $resp.version
        if (-not $ver) { $ver = $resp.contract_version }
        Write-Host "    ok id=$id version=$ver change=$($resp.change_type)"
        $pushed++
    }

    Write-Host "[+] Done — applied $pushed synthetic SLA file(s)"
    $os.Step('apply-synthetic-sla', 'succeeded', @{ count = $pushed; domains = ($domains -join ',') })
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-synthetic-sla', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-synthetic-sla', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDIeMN2cL93msFc
# URMSSUV9dJrky2VFRHoU3+Wzrrceb6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEILXYn882
# q/+EwSxRHHb8PCK+XSTgwG/bTBKStofVbqLwMAsGCSqGSIb3DQEBAQSCAgCLmVE2
# eSP9qgh28vspUkJBdTa8qmfmfEsgeI10CDkbCqkFOa2YNn6wjW+aqKOdGuENy0eD
# TS6UlTn6zYz1DictUbFWE+pnykDQxwXg+ka/yL/gR53FoznQdMGxU5w/4jc2ftKa
# HhPMbbYER18mQYMUTEOniah77f/7ub0tVG2gaINWJAU9Z6A7EXxYaLhmggCdXVeH
# uDuqxh9ok2v14lLTNPqkt7nojgP7rst1UJmV4QcrETwqVY7NenWcuVdVbN0QZZnt
# grEM5+iDifoOcqlxk7Sx9T4CilEKIylCoHpSdVuh1uSAw6Ura/Sj6h2uOaV2FfWq
# slWvD2f4WnGkWhBIQUSllh3VN08uGEplNSzWpQ15pThdmG52O2w+POaPOD2l5w/T
# 2Q7qd+8bzOnROLPPgjzqLuCLY4M/OOuB5fDnHF5dKBr/Rk8CH2UISiHeb9WYngiq
# sW+euOtyFAYwg3cotkjWN9GE0TJy4hMOkS5Y0LDNVzEPz2QKb65ZC+sIHkxRsY4o
# Zaiee2Z/+NRN7uOX4EhQz2kvKM4iE4oIi5GEus8qj/N/TzCmo2tWEjCtnHphL7l/
# 93i3KvBvIzDnMze6v64btB+e8SDqp34u9YG7DuYBILxW7yot1gCqYLzF3rLFsSqO
# YW8SZynsbhSyZGQjwyXaXeIaHbNdo8R5NS0vkqErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
