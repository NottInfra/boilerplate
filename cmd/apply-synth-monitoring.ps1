#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/lib/Tuf.ps1"
. "$PSScriptRoot/lib/Ca.ps1"
. "$PSScriptRoot/lib/Http.ps1"
. "$PSScriptRoot/lib/Env.ps1"
. "$PSScriptRoot/lib/Yaml.ps1"
. "$PSScriptRoot/lib/OpenSearch.ps1"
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
    $os.Step('apply-synth-monitoring', 'started')

    $domains = @($Project.Get('public.domains')) |
        ForEach-Object { [string]$_ } |
        Where-Object { $_ -and $_ -notmatch '^\{' }
    if (-not $domains -or $domains.Count -eq 0) {
        throw '[!] public.domains required in project.cfg (real domain names, not placeholders)'
    }

    $dnsA = @($Project.Get('public.dns.A')) |
        ForEach-Object { [string]$_ } |
        Where-Object { $_ }
    if (-not $dnsA -or $dnsA.Count -eq 0) {
        $dnsA = @('@', 'www')
    }

    $hostLabel = ([string]$Project.Get('public.ingress.type')).Trim().ToLower()
    if ([string]::IsNullOrWhiteSpace($hostLabel)) { $hostLabel = 'external' }

    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($domain in $domains) {
        $domain = $domain.Trim().TrimEnd('.')
        if (-not $domain) { continue }
        foreach ($name in $dnsA) {
            $name = $name.Trim()
            if (-not $name) { continue }
            $vhost = switch ($name) {
                '@' { $domain }
                default { "$name.$domain" }
            }
            $rows.Add([ordered]@{
                    targets = @("https://$vhost")
                    labels  = [ordered]@{
                        service = $Project.Require('project')
                        host    = $hostLabel
                        vhost   = $vhost
                    }
                })
        }
    }
    if ($rows.Count -eq 0) { throw '[!] no blackbox HTTPS targets derived from public.domains / public.dns.A' }

    $payload = @($rows.ToArray())
    # file_sd expects [{targets,labels}, ...] — do not use -AsArray (double-wraps arrays → [[...]]).
    $json = ConvertTo-Json -InputObject $payload -Depth 10
    if ($payload.Count -eq 1 -and $json -notmatch '^\s*\[') { $json = "[`n$json`n]" }

    $root = $Project.Require('remotes.configs.root').TrimEnd('/', '.git')
    $remoteUrl = "$root/blackbox-targets.git"
    $relPath = "https/$($Project.Require('project')).json"

    Write-Host "[+] blackbox-targets (project=$($Project.Require('project')), domains=$($domains -join ', '), host=$hostLabel)"
    Write-Host "[+] remote=$remoteUrl path=$relPath"

    $git = [SourceControl]::new($Env, $Settings, $remoteUrl, [GitHub]::new(), [GitLab]::new($Env))
    try {
        $git.Sync()
        $git.WriteContent($relPath, ($json.TrimEnd() + "`n"))
        $git.CommitAndPush("chore(blackbox): $($Project.Require('project'))")
    }
    finally {
        $git.Cleanup()
    }

    Write-Host '[+] Done — blackbox-targets'
    $os.Step('apply-synth-monitoring', 'succeeded')
}
catch {
    if ($_.Exception.Message -like '*UNSIGNED_SETTINGS_CFG*') {
        if (-not $os) { $os = [OpenSearch]::new($Env, $Project, "$($Project.Require('project'))-cmd", $Http) }
        if (-not $os.Url) { $os.Url = $os.PinnedPublicUrl.TrimEnd('/') }
        $os.Step('apply-synth-monitoring', 'failed', @{ event = 'unsigned_settings_cfg'; error = $_.Exception.Message })
    }
    elseif ($os) {
        $os.Step('apply-synth-monitoring', 'failed', @{ error = $_.Exception.Message })
    }
    throw
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDNggHKqUXNi2HA
# 2zbHEWqW0AVLo/BtXWRybhvevQNrsKCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEILgknQ30
# EGZ5z71BXKiUVktOuREHVdsx9t03Q0PZ9erxMAsGCSqGSIb3DQEBAQSCAgAXjKY9
# hmU1cv9np8YlXFeCjWGZBhvNGFm9IjnZwn9EKBs+qqekMpfwYQQi3lBhG2iZtyae
# xojNmsSGLETlkuA9NAcYKwNI+tKozttrn5BQnLpnicpWjFwUER3f3AmqGRaLMvNl
# aYCIFUO/6DfphQoqqfsClnGIgwljmw1CVfYQstMbBuZC9Y59LSD/s69A3qbd88Vb
# 9N4405GdHeycts6A5wTKMJo8WBK2r7r7+/b4VM0OSSVUC5oWKHUbEsRhQfqSu3Mx
# rkZO+yYERLi/T+f5CaO36n9+C8On9NRQrjgpKGwM6ecP14t8SEOgZEwagoV/Goce
# MM3AvBQ5IZ+2rFoCo4RALeHpnZ8claFaZ68WmMSNR/5SwO7xwiHPj9xO7ahs3gUg
# 3/j23O30tMR423asLoAjIEIM4vhIMGz6cq/lxBlLIAbG6ib9lS7ElbTlZ5PFje4M
# xurUW7L7u+ZHEyB8G7cUJ2MpojOPjl6nwOACkGgPappBnNu0t8LGEynYY6ULftoJ
# 9jsmtoybr5FHNMrZyJkgT5obEn5OmQMMp31tT9Zwfg/Fa4Ynaw7G82QsovXq5f6M
# R4hejCJTz61bwiWQzXv8uzLqIp0OJ0F+rRn9/S75yDdlhD6sYGr9VgrP0+X4B3s4
# K4Fb0oZCrN5YpcDMgCULpgAjLYy6O6TuT1NqwKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
