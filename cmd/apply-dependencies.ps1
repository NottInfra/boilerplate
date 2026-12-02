#!/usr/bin/env pwsh
# Push project.cfg dependencies + maintenance block to maintenance-svc (Keycloak-protected POST /v1/services).
# Usage: ./cmd/apply-dependencies.ps1
# Browser login for a Bearer token; maintenance-svc enforces operator auth/roles server-side.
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
    $os.Step('apply-dependencies', 'started')

    $service = [string]$Project.Require('project')
    $deps = $Project.Get('dependencies')
    if (-not $deps) {
        throw '[!] project.cfg missing dependencies (declare upstream services — see .cursor/rules/add-maintenance.mdc)'
    }
    $upstream = @($deps.upstream)
    if (-not $upstream -or $upstream.Count -eq 0) {
        Write-Host '[i] dependencies.upstream is empty — pushing empty list (ensure that is intentional)'
        $upstream = @()
    }

    $maint = $Project.Get('maintenance')
    if (-not $maint) {
        throw '[!] project.cfg missing maintenance block (type)'
    }
    $maintType = [string]$maint.type
    if ([string]::IsNullOrWhiteSpace($maintType)) {
        throw '[!] maintenance.type required (e.g. HTTP)'
    }

    $upstreamPayload = @(
        foreach ($u in $upstream) {
            $name = [string]$u.service
            if ([string]::IsNullOrWhiteSpace($name)) {
                throw '[!] dependencies.upstream entry missing service'
            }
            $required = $true
            if ($null -ne $u.required) {
                $required = [bool]$u.required
            }
            @{ service = $name; required = $required }
        }
    )

    $bodyObj = @{
        service      = $service
        dependencies = @{ upstream = $upstreamPayload }
        maintenance  = @{
            type = $maintType
        }
    }
    $body = $bodyObj | ConvertTo-Json -Depth 8 -Compress

    $maintenanceUrl = $Env.Get('MAINTENANCE_SVC_URL')
    if ([string]::IsNullOrWhiteSpace($maintenanceUrl)) {
        $maintenanceUrl = 'https://maintenance.nottinfra.co.uk'
    }
    $maintenanceUrl = $maintenanceUrl.TrimEnd('/')

    $kc = [Keycloak]::new($Env, $Settings)
    Write-Host "[+] Authenticating via browser against $($kc.RealmBase()) (redirect $($kc.RedirectUri))"
    $token = $kc.BrowserToken()

    $uri = "$maintenanceUrl/v1/services"
    Write-Host "[+] Pushing dependencies for $service → $uri ($($upstreamPayload.Count) upstream)"
    try {
        $resp = Invoke-RestMethod -Method Post -Uri $uri -Headers @{
            Authorization  = "Bearer $token"
            'Content-Type' = 'application/json'
            Accept         = 'application/json'
        } -Body $body
    }
    catch {
        $detail = $_.Exception.Message
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
            $detail = $_.ErrorDetails.Message
        }
        throw "[!] failed to push dependencies: $detail"
    }

    $id = $resp.id
    if (-not $id) { $id = $resp.service_id }
    if (-not $id) { $id = $service }
    Write-Host "    ok service=$id type=$maintType upstream=$($upstreamPayload.Count)"
    Write-Host '[+] Done — applied dependencies'
    $os.Step('apply-dependencies', 'succeeded', @{
            service  = $service
            upstream = $upstreamPayload.Count
            type     = $maintType
        })
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-dependencies', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-dependencies', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAU1+4ue0y0z5NE
# LCYycfGqc7DnYoq3+GYzzIHzqlMO16CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIAQeqWb1
# 6TYkQ0OkHgAyETOsIm7OqUt0Y42LU2Dj5Q9+MAsGCSqGSIb3DQEBAQSCAgCczZp8
# sjqDPU5jmZUhuJlausfWYfyP0OVus41HTmOGvU6m8eEzp2RPtX/439h4xUzjVKmP
# 6EDEzL40+w1ER2fIFYtMKdOHM9/993ifcgiDBG8m69VS/iLfrNDsr32T8C+s8IJx
# u1Rj6z/Bd70Kkstff0kLsO6NE0rnmm22fik+dieRkpvouCM98t2EYwcAwxkfSXmC
# 4ebH1jcsuVO+bny/rIKyjpbhctckn/YkhEWPycA7oCng1dAapogxr2tZ3FMr91IY
# r0TMUhbthsWIX74YX1ibZ9z++l2R3CoeRZUR4LhxiriuR/WZ3yTM5630wviM5JOh
# evtebfeVBsJn+N3L4ljD1BOKwAQc32ue5DXNwI9Qi9gxiGZbGB0KUBQK1eY/FvyZ
# uizuA5dAk+Fo+LCit/q7QdtMKY49GS/DJ0mQHk7lttH3iZw6OrGmFGQpWsl93oRO
# otXuXDAAuWlr9rkFfoKbPpCLpXgpcnhQb5AFSWBAjhS9VZK72cAfCK6fkjoeMf9F
# tM23eSKO5P+axgs1+h2GZuI36fOF9ObznSBe8eYieSBFbdFkiIIc2jmKZUULrA9X
# b/wjTKBMd0q4CC6n+z5eyrpLz6HbQNF6L26OFXxirV84A2lwqBj0cDn5C/NaE+a7
# XU7WnKAPXUJFPGm9xxgcbvB8HCmm1xDE4MHifqErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
