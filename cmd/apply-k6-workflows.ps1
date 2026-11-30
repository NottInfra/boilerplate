#!/usr/bin/env pwsh
# Push contracts/k6.yml + testing/k6/*.js to k6-svc (Keycloak-protected POST /v1/workflows).
# Schedules both test.<domain> and live apex hosts. After push, checks recent run findings
# against previous baselines and alerts via Alertmanager (Telegram) when outside bounds.
# Also pushes testing/k6/.env → Vault secret/{ENV}-{project}-k6 and tells k6-svc that path.
# Usage: ./cmd/apply-k6-workflows.ps1
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/Keycloak.ps1"
. "$PSScriptRoot/lib/Vault.ps1"
. "$PSScriptRoot/lib/Grafana.ps1"
. "$PSScriptRoot/lib/AlertManager.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd")
    $os.Step('apply-k6-workflows', 'started')

    $projectName = $Project.Require('project')
    $contractPath = Join-Path (Get-Location) 'contracts/k6.yml'
    if (-not (Test-Path $contractPath)) {
        throw "[!] missing $contractPath"
    }

    $k6Dir = Join-Path (Get-Location) 'testing/k6'
    if (-not (Test-Path $k6Dir)) {
        throw "[!] missing $k6Dir"
    }

    $domains = @($Project.Get('public.domains')) |
        ForEach-Object { [string]$_ } |
        Where-Object { $_ -and $_ -notmatch '^\{' } |
        ForEach-Object { $_.Trim().TrimEnd('.') } |
        Where-Object { $_ }
    if (-not $domains -or $domains.Count -eq 0) {
        throw '[!] public.domains required in project.cfg (real domain names, not placeholders)'
    }

    $dnsA = @($Project.Get('public.dns.A')) |
        ForEach-Object { [string]$_ } |
        Where-Object { $_ }
    if (-not $dnsA -or $dnsA.Count -eq 0) { $dnsA = @('@', 'www', 'test') }
    if ($dnsA -notcontains 'test') {
        throw '[!] public.dns.A must include test (k6 schedule.test runs against the test subdomain)'
    }

    $hostsTest = [System.Collections.Generic.List[string]]::new()
    $hostsLive = [System.Collections.Generic.List[string]]::new()
    foreach ($domain in $domains) {
        $hostsTest.Add("test.$domain")
        $hostsLive.Add($domain)
    }

    $contract = Get-Content -Raw -Path $contractPath
    $wanted = @()
    $inWorkflows = $false
    foreach ($line in ($contract -split "`n")) {
        if ($line -match '^\s*workflows\s*:') { $inWorkflows = $true; continue }
        if ($inWorkflows) {
            if ($line -match '^\S') { break }
            if ($line -match '^\s*-\s*(.+)\s*$') {
                $name = $Matches[1].Trim().Trim('"', "'")
                if ($name) { $wanted += $name }
            }
        }
    }

    $scriptFiles = @(Get-ChildItem -Path $k6Dir -File | Where-Object {
            $_.Extension -eq '.js'
        } | Sort-Object Name)
    if ($scriptFiles.Count -eq 0) {
        throw "[!] no .js workflows in $k6Dir"
    }
    if ($wanted.Count -eq 0) {
        throw "[!] contracts/k6.yml workflows is empty — list basenames or use '*'"
    }
    if ($wanted -contains '*') {
        # keep all *.js
    }
    else {
        $scriptFiles = @($scriptFiles | Where-Object { $wanted -contains $_.Name })
        if ($scriptFiles.Count -eq 0) {
            throw "[!] contracts/k6.yml workflows listed, but none found under testing/k6"
        }
    }

    $scripts = [ordered]@{}
    foreach ($f in $scriptFiles) {
        $scripts[$f.Name] = Get-Content -Raw -Path $f.FullName
    }

    # Push testing/k6/.env to a dedicated Vault path (separate from live-{project}).
    $dotenvPath = Join-Path $k6Dir '.env'
    $vaultSecretPath = ''
    if (Test-Path $dotenvPath) {
        $staging = switch ($Env.Name.ToLower()) {
            'live' { 'live' }
            'test' { 'test' }
            default { throw "[!] apply-k6-workflows Vault push requires ENV=test|live (got $($Env.Name))" }
        }
        $vaultSecretPath = "$staging-$projectName-k6"
        $dotenv = @{}
        foreach ($line in (Get-Content -Path $dotenvPath)) {
            $t = $line.Trim()
            if (-not $t -or $t.StartsWith('#')) { continue }
            $i = $t.IndexOf('=')
            if ($i -lt 1) { continue }
            $k = $t.Substring(0, $i).Trim()
            $v = $t.Substring($i + 1).Trim()
            if ($v.Length -ge 2 -and (
                    ($v.StartsWith('"') -and $v.EndsWith('"')) -or
                    ($v.StartsWith("'") -and $v.EndsWith("'"))
                )) {
                $v = $v.Substring(1, $v.Length - 2)
            }
            if ($k) { $dotenv[$k] = $v }
        }
        $vault = [Vault]::new($Env)
        Write-Host "[+] Writing k6 secrets → secret/$vaultSecretPath ($($dotenv.Count) keys)"
        $vault.WriteSecret($vaultSecretPath, $dotenv)
    }
    else {
        Write-Host "[i] no testing/k6/.env — skipping Vault k6 secret (optional)"
    }

    $payload = [ordered]@{
        project           = $projectName
        hosts_test        = @($hostsTest.ToArray())
        hosts_live        = @($hostsLive.ToArray())
        contract          = $contract
        scripts           = $scripts
        vault_secret_path = $vaultSecretPath
    }
    $body = $payload | ConvertTo-Json -Depth 8 -Compress

    $k6Url = $Env.Get('K6_URL')
    if ([string]::IsNullOrWhiteSpace($k6Url)) {
        $k6Url = 'https://k6.nottinfra.co.uk'
    }
    $k6Url = $k6Url.TrimEnd('/')

    $kc = [Keycloak]::new($Env, $Settings)
    Write-Host "[+] Authenticating via browser against $($kc.RealmBase()) (redirect $($kc.RedirectUri))"
    $token = $kc.BrowserToken()
    $authHeaders = @{
        Authorization  = "Bearer $token"
        'Content-Type' = 'application/json'
        Accept         = 'application/json'
    }

    $uri = "$k6Url/v1/workflows"
    Write-Host "[+] Pushing k6 workflows → $uri (test=$($hostsTest -join ', '); live=$($hostsLive -join ', '); scripts=$($scripts.Keys -join ', '); vault=$vaultSecretPath)"
    try {
        $resp = Invoke-RestMethod -Method Post -Uri $uri -Headers $authHeaders -Body $body
    }
    catch {
        $detail = $_.Exception.Message
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
            $detail = $_.ErrorDetails.Message
        }
        throw "[!] failed to push k6 workflows: $detail"
    }

    Write-Host "    ok project=$($resp.project) version=$($resp.version) change=$($resp.change_type) workflows=$($resp.workflow_count)"

    # Compare latest vs previous findings; alert via Alertmanager when outside bounds.
    $findingsUri = "$k6Url/v1/runs/$projectName/findings-check"
    Write-Host "[+] Checking k6 findings vs previous baselines → $findingsUri"
    try {
        $findings = Invoke-RestMethod -Method Post -Uri $findingsUri -Headers $authHeaders
        $alerted = 0
        if ($findings.alerted) { $alerted = [int]$findings.alerted }
        if ($alerted -gt 0) {
            Write-Host "[!] $alerted finding(s) outside previous bounds — Alertmanager notified"
            foreach ($f in @($findings.findings)) {
                $msg = "k6 $($f.kind) $($f.host)/$($f.script): $($f.reasons -join '; ')"
                Write-Host "    - $msg"
                # Belt-and-suspenders: also fire from the apply host if k6-svc alerter is unset.
                try {
                    $sev = 'warning'
                    [AlertManager]::new($Settings, $Project).Alert($msg, $sev, 'K6Finding', 'k6-svc')
                }
                catch {
                    Write-Host "[i] local AlertManager post skipped: $($_.Exception.Message)"
                }
            }
        }
        else {
            Write-Host "[+] findings within previous bounds (pairs=$($findings.pairs_checked))"
        }
    }
    catch {
        Write-Host "[i] findings-check skipped: $($_.Exception.Message)"
    }

    $k6Dash = Join-Path (Get-Location) 'dashboards/grafana/k6.json'
    if (Test-Path $k6Dash) {
        Write-Host "[+] Applying Grafana k6 dashboard → $k6Dash"
        [Grafana]::new($Project, $Env).ImportFile($k6Dash)
    }
    else {
        Write-Host '[i] no dashboards/grafana/k6.json — skipping Grafana k6 dashboard'
    }

    Write-Host '[+] Done — k6 workflows applied'
    $os.Step('apply-k6-workflows', 'succeeded', @{
            hosts_test = ($hostsTest -join ',')
            hosts_live = ($hostsLive -join ',')
            scripts    = ($scripts.Keys -join ',')
            version    = $resp.version
            vault      = $vaultSecretPath
        })
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd") }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-k6-workflows', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-k6-workflows', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBh8V/5+YP03WkT
# iOjPK7TpZJzLIGldP+kyQKkN180jJ6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIHb81cFS
# F2hQDBRqZo6tcwnDAU+1Oj5ZoSM0WME7Iq20MAsGCSqGSIb3DQEBAQSCAgAbc0AF
# IIvrnQJmf5TsDUuVBZU7zSRxBb2siSbcztXaaLEfImGp2rPCWj2bEkleGKNtxchS
# bzp8vREtChjvZIzSeJ2Sn/F2klJ9bdBMn3w3cnFRUQV6UU4sS0c0qtTWFH8wPDml
# or4FHpCuMoM//5323Mef4ztWHTUkzvPXbpJkgc6Y9l3IyvHvf/fptEBjozhWeyxf
# vetrVcc+NRI30dmJbBIij23reps46Jc56T4Mpv8AYwI4mUhSdu5+lBrh5bWWNrWG
# 1ORr3WOI3KYZzJy5KMM+utBW3KjWU4BYmxXPiuZgEY4mEMUyoxhK5jVD+HVza+eD
# KSIEusypnZTW1ymBHxH209VF+6mV+UWalPm2q7cpsuodm1MB6FqIZyktPw1abkw/
# YUz6yLj1oCKwFatxQF2DhgqwipQOS6FD6P+oCoBpMosRL5KrMl92J4NAMtCAtjTO
# ZwmKjrDP/n0DD+lLkF+8Lh65GoWKkpvG0oSX9TPTZFVG8fafp/vhsWIeel+YFY6s
# VTfLpY3fNkNUeUAEeFpRHRj66V3VgFfjpcMCUYV+ySLS4ndcZL1dvmj6tjvdo0J6
# TQ768AScGpoVq1f8H2/l4ZEGp4LbbnkWM3UZKRuX9LLhwBjEthaX0/XXI0Zq1Wxo
# 9nqb/EYojvr11l7P55MYjJfT+ks5+8QQIwT4+qErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
