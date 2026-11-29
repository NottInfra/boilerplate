#!/usr/bin/env pwsh
# Push contracts/synthetics/*.yml to uptime-svc (Keycloak-protected POST /v1/contracts).
# Usage: ./cmd/apply-synthetic-sla.ps1
# Injects public.domains from project.cfg into each contract (domains are not authored in YAML).
# Browser login for a Bearer token; uptime-svc enforces operator auth/roles server-side.
# Redirect URI: settings.cfg LOCAL.KEYCLOAK.OAUTH_REDIRECT_URL (must be allowed on the Keycloak client).
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/Keycloak.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd")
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

    $uptimeUrl = $Env.Get('UPTIME_URL')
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
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd") }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-synthetic-sla', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-synthetic-sla', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}
