#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/Gitleaks.ps1"
. "$PSScriptRoot/lib/GitHub.ps1"
. "$PSScriptRoot/lib/GitLab.ps1"
. "$PSScriptRoot/lib/SourceControl.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-commit', 'started')

    $channel = switch ($Env.Name.ToLower()) {
        'live' { 'live' }
        { $_ -in @('test', 'development', 'dev') } { 'test' }
        default { throw "[!] apply-commit requires development, test, or live (got $($Env.Name))" }
    }

    foreach ($name in @('live', 'test')) {
        $remote = $Project.Require("remotes.$name.remote")
        $url = $Project.Require("remotes.$name.url")
        git remote get-url $remote 2>$null
        if ($LASTEXITCODE -eq 0) { git remote set-url $remote $url }
        else { git remote add $remote $url }
    }

    $targetRemote = $Project.Require("remotes.$channel.remote")
    $targetUrl = $Project.Require("remotes.$channel.url")
    $targetBranch = $Project.Require("remotes.$channel.branch")

    Write-Host ''
    Write-Host "[+] Push target: $channel → $targetRemote / $targetBranch (ENV=$($Env.Name))"

    [Gitleaks]::new().Scan()

    $git = [SourceControl]::new($Env, $Settings, $targetUrl, [GitHub]::new(), [GitLab]::new($Env))
    $paths = $git.PromptCommitPaths()
    $msg = $git.PromptCommitMessage()
    $git.Commit($msg, $paths)
    # PR title / branch slug = conventional header only (type[(scope)][!]: description)
    $prTitle = (($msg -replace "`r", '') -split "`n")[0].Trim()
    if ([string]::IsNullOrWhiteSpace($prTitle)) { $prTitle = $msg.Trim() }

    Write-Host ''
    Write-Host 'Commit destination:'
    Write-Host '  1) New branch (default)'
    Write-Host '  2) Existing branch'
    Write-Host "  3) Push directly to $targetBranch"
    $dest = Read-Host 'Choose [1-3]'
    if ([string]::IsNullOrWhiteSpace($dest)) { $dest = '1' }

    if ($dest -eq '3') {
        git push $targetRemote "HEAD:$targetBranch"
        Write-Host "[+] Pushing $channel → $targetRemote $targetBranch ($($Project.Require('project')))"
    }
    else {
        if ($dest -eq '2') {
            $branch = $git.PromptExistingBranch($targetRemote, $targetBranch)
            $git.ApplyHeadToExistingBranch($branch, $targetRemote, $targetBranch)
        }
        else {
            if ($dest -ne '1') { throw "[!] invalid destination choice: $dest" }
            $slug = $prTitle -replace '\s+', '-' -replace '[~^:?*\[\\]', '' -replace '\.+', '.'
            if ([string]::IsNullOrWhiteSpace($slug)) { throw '[!] Commit message cannot produce a valid branch name' }
            $branch = $git.CreateBranch("pull-request/$slug", $targetRemote)
            $git.PreparePullRequestBranch($branch, $targetRemote, $targetBranch)
        }

        $git.PushBranch($targetRemote, $branch)
        Write-Host "[+] Pushed $branch → $targetRemote"

        if ((Read-Host "Create pull request into ${targetBranch}? [y/N]") -match '^[yY]$') {
            $prUrl = $git.CreatePullRequest($branch, $targetBranch, $prTitle)
            Write-Host "[+] PR $branch → $targetBranch ($prUrl)"
        }
        else {
            Write-Host "[+] No PR — branch $branch left on $targetRemote"
        }
    }
    $os.Step('apply-commit', 'succeeded')
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-commit', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-commit', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBFrmOUMZjSF5EM
# pNFP4aYuWnPy3QVcXbX1Y23gRGoPH6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIF1XXPzu
# lC5IH7NGfpcNCYZC8kuGGjUkTUon88/ySWqVMAsGCSqGSIb3DQEBAQSCAgAma5KP
# KROxHJU+h38B0j1ElxP0bWKdoJsoBlSiESNWRwo658iapVpUABnnt9GHjckjnIas
# mki0FjL8pCmadTIClBrxClSSu8W1ByVBHjJjsZlE1XWCrQkb8oTEEdAvHSLqIpnl
# e6RZZ5hRQOLQI2bBzqEIx5c+Deoe1bD6/zJ/wFB/Z6CJLDd6itXN3mU6gTQOzXqh
# fsUgJ9SmYC4LW4FqnvsZepI+XuvZIkvJvuoaWDPN3AsqmtsISDxJO7daAwmo1W8j
# yv/u/wke+4TeZ5zLNDs2aNH20msm5mlpCkqpUGNHwJ1boajY3qOAT5+iQX2LKM6g
# wfEysngkt3f7oB/eIYOBXqcagQxo7/XkhyQ9wewg10cBT3FxTrAoWoP1GsC9vCQG
# NOi1e7SHh6FBlhV98jcIzuZ4KbndfqaDebtdjL/dUgXQUSdQLUbM2S9GizJBAH26
# Ap7UfuUmg6Jre4fjObGGFx46k48nxrHMwksAJkan4zzhtVHV24yEdOT78q7DwL+3
# xLahUIYbLw3NnSiVpORk5Woeuj5Cu2V/NtJCbk9pIzmEJdXd6QYQGfPoQMgEtGWM
# KJG5ZsZOEWQ4mO2BOkaImK6rIXfDC9eQ9HZ7Rx1zhd3blRMrMiDzXITPWkFuB2KW
# LZvJr6DAQNoJ0CD1PJlbOBd3rIYSIh2u4Mc596ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
