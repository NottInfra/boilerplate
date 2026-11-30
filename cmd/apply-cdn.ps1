#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/Spaceship.ps1"
. "$PSScriptRoot/lib/S3.ps1"
. "$PSScriptRoot/lib/Cloudflare.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-cdn', 'started')

    $domains = @($Project.Get('public.domains')) | ForEach-Object { [string]$_ } | Where-Object { $_ -and $_ -notmatch '^\{' }
    if (-not $domains -or $domains.Count -eq 0) {
        throw '[!] public.domains required in project.cfg (real domain names, not placeholders)'
    }

    $s3 = [S3]::new($Env, $Settings, $Project)
    $hosts = @($domains | ForEach-Object { "cdn.$_" })

    Write-Host "[+] DNS before Cloudflare ($($hosts -join ', '))"
    & "$PSScriptRoot/apply-dns.ps1"

    $cf = [Cloudflare]::new($Env, $Settings, $Project)
    $kind = if ("$env:NETWORK" -eq 'cluster') { 'CLUSTER' } else { 'PUBLIC' }
    $origin = $Settings.Require("ONPREM.ENDPOINTS.MINIO.$kind")
    foreach ($hostName in $hosts) {
        $cf.AttachOrigin($hostName, $origin)
    }

    $s3.EnsurePublic()
    Write-Host "[+] CDN linked to MinIO public bucket $($s3.Bucket)"

    Write-Host ''
    $answer = Read-Host "Publish assets/cdn to the project CDN ($($hosts -join ', '))? [y/N]"
    if ($answer -notmatch '^[yY]$') {
        Write-Host '[=] publish skipped'
        $os.Step('apply-cdn', 'succeeded', @{ publish = 'skipped' })
        return
    }

    if (-not (Test-Path -LiteralPath 'assets/cdn')) { throw '[!] missing assets/cdn' }
    $s3.Publish('assets/cdn')
    Write-Host '[+] Done — cdn'
    $os.Step('apply-cdn', 'succeeded', @{ publish = 'pushed'; bucket = $s3.Bucket })
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-cdn', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-cdn', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCcrLKsXxRpTsA9
# fEKz4nn8VGCxmW6FSbIDnWQWQxx5J6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIOOt1wCt
# zq2urVngNUNaw0s8S2lNuWKthuFVMylP8DiyMAsGCSqGSIb3DQEBAQSCAgA33b8g
# akAUWaJ+nXnw8KB/b5I/c2BwvEbpxkxpd183TnfBsJIi/aODbrNITYhmjQ9craS1
# cOMh7EPy2I1VQdc504aWgw4Kf3z8v1P0taA8jtx+DI+Gznr5TRDtT74tcoKNSSrU
# qrKrjuBuFjxre6JbTdTr/YPHKvKaNgIIzxAnRf1pho8/eHUslE5FfSyYdJlOZwD9
# OfGS8opDY8dzIOSeR+hBX6XHnbh59OQ8Pz7M5cM4H6ddLVhG9CEaSm+NUhvx+rXA
# rpQN/wLFTuUYRLaBn9AUVwPhta1fOy9rNRo8inONkFNSNsNXOYKyDMHXYy1oVRvo
# TJ9DpUFwdZvOXfSPU20ixy0k+4SpPyaDCf7eC9LKZ63YUe63dlpu66zhs8u/j4gi
# lBaiXgMWegn3GImrNfvswhX6tIZe4aZo86Xzb0olXCyQyAsjafcqHT4a7rXVxqHM
# JOh1gXrX44hhJuqcwRhMkNmebezfp3qCTZEgdpMVEamTieRHlqKhDhq/Oy8wClVw
# pV9BnuilOMvwhBgX/XvulsQJzu9Fw1ySlYkuejshM0hdJL4ZUEw3deK1crPBcJ0v
# cJKl7fJ/d+gIlaN+I4SatlDUnpgSOTFROK4gt9nqj3Y6tMUV2QxPqaAfx/n6LG7M
# UNCq5SV7YcHE+rdEl9fsBriAnXBUEPhALvUwSKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
