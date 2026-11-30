class AlertManager {
    hidden [string]$Url
    hidden [string]$ProjectName
    hidden [Http]$Http

    AlertManager([object]$Settings, [object]$Project, [Http]$Http) {
        if (-not $Http) { throw '[!] AlertManager requires Http' }
        $this.Http = $Http
        $this.ProjectName = $Project.Require('project')
        $inCluster = "$env:NETWORK" -eq 'cluster' -or "$env:GITHUB_ACTIONS" -eq 'true'
        $which = if ($inCluster) { 'CLUSTER' } else { 'PUBLIC' }
        $this.Url = ([string]$Settings.Require("ONPREM.ENDPOINTS.ALERTMANAGER.$which")).TrimEnd('/')
    }

    [void] Alert([string]$Message, [string]$Severity, [string]$AlertName, [string]$Service) {
        if ([string]::IsNullOrWhiteSpace($Message)) { return }
        if ([string]::IsNullOrWhiteSpace($Severity)) { $Severity = 'warning' }
        if ([string]::IsNullOrWhiteSpace($AlertName)) { throw '[!] AlertName is required' }
        if ([string]::IsNullOrWhiteSpace($Service)) { throw '[!] Service is required' }
        $summary = "$($this.ProjectName): $Message"
        $alert = [ordered]@{
            labels      = [ordered]@{
                alertname = $AlertName
                severity  = $Severity
                project   = $this.ProjectName
                service   = $Service
            }
            annotations = [ordered]@{
                summary     = $summary
                description = $summary
            }
        }
        $body = '[' + ($alert | ConvertTo-Json -Depth 6 -Compress) + ']'
        Write-Host "[+] AlertManager $summary"
        $this.Http.Call(@{
                Method      = 'POST'
                Uri         = "$($this.Url)/api/v2/alerts"
                Body        = $body
                ContentType = 'application/json'
                TimeoutSec  = 30
            }) | Out-Null
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCALo0P0lgOC/2Td
# MO+OKhy+BqofGBRPVGTfO4x9cLNyMKCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIBQ0xbmp
# wEtY9lHOvHZHR3KSROYg3ZcW0xSsrbwIz607MAsGCSqGSIb3DQEBAQSCAgBZ9GuL
# kNnNIeZyFzkVfKmPzybgltksA15tTAsKxOkXx8+bmPk3jDTatrPSZD3i7eXiiM8g
# GEQYMc2hCuQiac92EFQAF+QKJqaFFSGV159wemsupCkkyq3qGLTZp0y8gRbdf5uY
# 3ANnWSyFTHFNJrVHDzautRuZybtGx7n4mNojVjnDF+BvhLL6uOvQtUfC2GGVdueH
# uTvych3wRX2dnkaTSWfi2VOrpzlTbdkmMJ2AYfgAPMz+oBffyEwLLlhzdpmem5L8
# di2cyy/1s/euNKuReVzyso4qbUxhDbmCIhftZZnVS3Ykiio7fIWiFebBp8Jx3M++
# tr6D8deroA3XvROzs0wwj4UxXj/jgy5CCp/DpeqNoFLcg0DG55s6Ws533+kPMGcx
# hxzH/FH6W4TG7qtGq0bu+QZ4wr78oNVeZMWauE0jQE+mnLl0Ur/7lLojR/bG+mO2
# 0bFEb8HKtP5as8/qVku84QW2aAMSY1ZPM4MayV0xUVuZ+goz+yPolSED+kY4PbUG
# JQd0c0n+3JMRoG0WveMWecj2lM79B76ybwbT5KQgcri35OJ8KgOTygzx2ysMfr7w
# wWiAM6AP/52TxYp1Z5kRWM6s8nCB/SXmRLgfGtYRcq6aVuP8DgtCMad2WfieEflf
# SCkzJbcG+Mb6w8LAcSgOGggDKRGFaRGXxYEvaaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
