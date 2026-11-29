#!/usr/bin/env pwsh
# Push contracts/licenses/*.yml to licensing-svc (Keycloak-protected POST /v1/policies).
# Usage: ./cmd/apply-licenses.ps1
# Browser login for a Bearer token; licensing-svc enforces operator auth/roles server-side.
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

    $licensingUrl = $Env.Get('LICENSING_URL')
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
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd") }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-licenses', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-licenses', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}
