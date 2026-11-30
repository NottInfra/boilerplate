#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
. "$PSScriptRoot/lib/PostgreSql.ps1"

$Env = [Env]::new()
$Project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$Http = [Http]::new([Ca]::new([Tuf]::new()))
$os = $null
try {
    $Settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
    $Env.BindConfig($Settings, $Project)
    $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http)
    $os.Step('apply-db', 'started')
    if (-not (Test-Path 'assets/db.sql')) { throw '[!] Missing assets/db.sql' }
    if (-not (Get-Command psql -ErrorAction SilentlyContinue)) { throw '[!] psql required' }

    $pg = [PostgreSql]::new($Env, $Settings, $Project)
    $pg.EnsureDatabase()
    Write-Host '[+] Applying schema → assets/db.sql'
    $pg.ExecFile('assets/db.sql')
    Write-Host '[+] Done — db schema'
    $os.Step('apply-db', 'succeeded')
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-db', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-db', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCC4zPwq62iVV97T
# /pFjCdwzm9ofiFkr4is3ANI+kOxt96CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIItyQ3Ka
# HSmWcfZZ1GfKovIcOy/dH8VZEtGX/xbAyR3+MAsGCSqGSIb3DQEBAQSCAgB2Grnm
# T3UdgUGNOMmwrP/7k3IXxhbfKUcDKY6pCgbYoJS9cq2Nf7ToJrD4xwxKVVJdyXzU
# cTNxaOAZzto7agFN3wPjkYxcyUqQ0WdlsYnummWKTUaSPBxfTnIRHwS42RLPERDZ
# bSbPhsz2par0Vwo5hVMEX+l0HblVHxfwxe42uCeklYi98DecM3E4QYYNapDntouD
# rB8Ba4YOstnclrAhh9WJFxj0k+bSSCGA/F2ed8xQ8w24LyR3qA04LGL5+OrvUmDx
# M+Y1eYOOtPm1JvESPBVywA+mOWLk+eIYCuKSuUP1O3eGsR3ZelTRr2N52W1srz/W
# ymhKpQmQFOUiH8vXTkp92MBR3Fvx4PTSXyKs+lY8BmW9gBtRQAWzZTnyj+P3FOdh
# 3Irs8dcKGPMoC7n3M1RV3cScAIOUdWKgqOt8XhCS0AsFOHCGhx6VHO09IGscvhFN
# N40uc/7+i0zJfHPGLWmcZEQnsYaw6E5MipL0CyRegm4AmOcDyiF0/CdfML5ZuDqc
# 2596aOhi1DeOMGK/pbJQNEosBmme8H33udk9ZL73ouoLUFimq+gBgBl3Lx9AxHTV
# mkMcdJxLVqs0T8At2yzdDruAmN4LejVpWXzbJQnYbI2rM4ElFSnwldJlKNEhUrGn
# K66mX0lUZuaele8RkuHk2+TNBD+OLz3+6t8bwKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
