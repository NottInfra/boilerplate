#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/PostgreSql.ps1"
. "$PSScriptRoot/lib/Vault.ps1"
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
    [PostgreSql]::new($Env, $Settings, $Project) | Out-Null
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-env', 'started')

    $vault = [Vault]::new($Env, $Http)
    $vault.Health()

    $staging = $vault.Staging()
    $secret = "$staging-$($Project.Require('project'))"
    $configSecret = "$staging-$($Project.Require('project'))-config"
    $data = $Env.MergedData($Settings, $Project)
    $diffSecret = $vault.Compare($secret, $data)

    $flat = @{}
    $pending = [System.Collections.Generic.Stack[object]]::new()
    $pending.Push(@{ Node = $Settings.Get(''); Prefix = '' })
    while ($pending.Count -gt 0) {
        $frame = $pending.Pop()
        $node = $frame.Node
        $prefix = [string]$frame.Prefix
        if ($null -eq $node) { continue }
        if ($node -is [System.Collections.IDictionary]) {
            foreach ($key in @($node.Keys)) {
                $path = if ($prefix) { "$prefix.$key" } else { [string]$key }
                $pending.Push(@{ Node = $node[$key]; Prefix = $path })
            }
            continue
        }
        $notes = @($node.PSObject.Properties | Where-Object { $_.MemberType -eq 'NoteProperty' })
        if ($notes.Count -gt 0 -and $node -isnot [string]) {
            foreach ($prop in $notes) {
                $path = if ($prefix) { "$prefix.$($prop.Name)" } else { [string]$prop.Name }
                $pending.Push(@{ Node = $prop.Value; Prefix = $path })
            }
            continue
        }
        if ($node -is [System.Collections.IList]) { continue }
        $flat[$prefix] = [string]$node
    }
    $diffConfig = $vault.Compare($configSecret, $flat)

    $ciVars = @{
        VAULT_URL           = $data['VAULT_URL']
        VAULT_TOKEN         = $data['VAULT_TOKEN']
        VAULT_SECRET_PREFIX = $staging
    }
    if (-not $ciVars.VAULT_URL) { throw '[!] VAULT_URL missing in env file' }
    if (-not $ciVars.VAULT_TOKEN) { throw '[!] VAULT_TOKEN missing in env file' }

    $remoteUrl = $Project.Require("remotes.$staging.url")
    $ciLabel = if ($Env.Name -eq 'live') { "GitHub $remoteUrl" } else { "GitLab $remoteUrl" }

    Write-Host ''
    Write-Host "Vault @ $($vault.Addr)"
    Write-Host "Project: $($Project.Require('project'))"
    Write-Host "[i] $staging : secret/$secret"
    Write-Host "    source: .env.shared + $($Env.LoadedFile)"
    Write-Host "    added=$($diffSecret.Added) changed=$($diffSecret.Changed) unchanged=$($diffSecret.Unchanged) removed=$($diffSecret.Removed)"
    Write-Host "[i] config : secret/$configSecret"
    Write-Host '    source: settings.cfg'
    Write-Host "    keys=$($flat.Count) added=$($diffConfig.Added) changed=$($diffConfig.Changed) unchanged=$($diffConfig.Unchanged) removed=$($diffConfig.Removed)"
    Write-Host "[i] CI → $ciLabel"
    foreach ($key in ($ciVars.Keys | Sort-Object)) {
        $display = if ($key -match '(?i)(TOKEN|PASSWORD|PRIVATE_KEY)$') { '***' } else { $ciVars[$key] }
        Write-Host "    $key=$display"
    }

    if ((Read-Host 'Apply? [y/N]') -notmatch '^[yY]$') {
        Write-Host '[=] skipped'
        $os.Step('apply-env', 'skipped')
        return
    }

    $vault.WriteSecret($secret, $data)
    Write-Host "[+] secret/$secret updated"

    $vault.WriteSecret($configSecret, $flat)
    Write-Host "[+] secret/$configSecret updated ($($flat.Count) keys)"

    $ci = [SourceControl]::new($Env, $Settings, $remoteUrl, [GitHub]::new(), [GitLab]::new($Env))
    $ci.SetCiVars($ciVars)

    Write-Host '[+] Done'
    $os.Step('apply-env', 'succeeded')
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-env', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-env', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDX0PtS5yXPE9Lm
# UOdv4MS3Vbwyo36yENCRgMFyW0V+8qCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIPyjqg4/
# hHsD5IVAV1AcyK2dPYd9zk+RQiVwd75Vl45tMAsGCSqGSIb3DQEBAQSCAgAj9z0e
# GlMLUnGxOW6pNy3ZuvSa1sPy7IV7Kt67pAJQ1j7jQ3GApGCcVQadBX+1Es+RcKuD
# +cWg5W8GRj8YtlF2KsUdZbdl3MOFN/3uO1eaTho4YXfdG52WJ6HcDkskBBtxe8VC
# QfCiBtoMLQS1qfuym1/RVNDpGXpzwTndRKrwaqVLDzlNA8Wyk7ejfeV0yG74vejJ
# UJ5i9DNjFd8NCc5cRqqqkEprrJmcdOnTFHBEUnkh0MP3sN4US4bBvOXucP7hQXdp
# cp8u1YuyjWFADbJmDEOM4bqfMx5L8ehR/4HRNdpa+Dm9PMVGRcyiyibpm/WYZLDR
# x5qCZ6x/U7IYSGaVbB0LmbFYaoszvC1z7vwPcubPfe75V/OdQlUTVvwyolzuyNei
# tP5j9ziKZmDSvTektd8LATlDjk5fe7lBPKlrq52IWBaZlEJyV/i9qQBbSxag0WRW
# gtFU3FqTO5KuhAf4j2otUQke5zkhYkDX9iDDhh9MxJcRHEIRlWc1XrD5N1qpdghF
# dHD2aAATTgw08Bk3x7Q8Hopb/EpzAP90up1Hy4nhO9x/GA/j/kD2C3yoT5jr6ws7
# ETbXSuVvPKqCfzmIC7DGCwYcR5aMv5IOdD2yy/8pjhGRttngMEmanASBB6sBJu1q
# Vaad05PopLkLWGHXX8R+VZBlQxAgJ1On3I8L+aErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
