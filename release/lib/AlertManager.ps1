class AlertManager {
    hidden [string]$Url
    hidden [string]$ProjectName

    AlertManager([object]$Settings, [object]$Project) {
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
        Invoke-RestMethod -Method Post -Uri "$($this.Url)/api/v2/alerts" `
            -ContentType 'application/json' -Body $body -SkipCertificateCheck -TimeoutSec 30 | Out-Null
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCD1MzXNzOu+MpOQ
# koXrBI1v56H6cF09kaqiUgpHDqIWeKCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIHhj8Nih
# UhZJ7E6RyzIO1sz2Ka/SjSlHyxDCc5P6dMmaMAsGCSqGSIb3DQEBAQSCAgBtOQPz
# wwseey6Z6c3aeu8TqQkN9DnfwLuAukREczFqmOb8QsZ9Vz+xd+Cw+oJSwwxKjmL7
# 9BLeCljtuBJm2DROkewrLg0AW+XBLRQ4wLWBmWmpbhbGLSXAQ1+dlZ3qyFIWwuHk
# OiDA0EPLaWriu7UT4UJ6q31OeD9Te4vXvtr6O1PPgZUG+4Kfqsn7pmJmT1kEIA62
# LgXZEAV5O+QO0x/iftr3fP0+xY4TDQgQeOlh/7J89yi/Vbpjg4H72gTG6XIU975p
# URTL0Y685EfR9/iGfJKFWPkNOD684RJw1cdae+zDNoatT2b5ianjiJBbrNDgO40a
# Xp6zsd/h7xeW25axN54xc8KJ3pPrMvKrj5ds0RDnRDhIn68E7oBbHXxW64tf888u
# dy9Fwx8Hv3LUp6SSZokfZvrZi4C/Ry3sKHP2B9c3FL1hSdTsegz0bm10UeEFbozm
# mJeUbQtrQxuXmoxQkb00kbcJktIW5Fpq/4zXficDzEXSynIfVDoiXsXRFLw5kSRo
# HNgTMunAQ7EjKoD5/wHKKiSNy2cDmZgJMrirGQkw9Bx8VohPJAZgtDaOoBwlwVWR
# QmteciRHLmCTMWSW83LLDcoepf/zCQfmwLlXBEkbSxtsI42pUNJWl0WdK39ZolAp
# af0ZGYvdBnp6LuAcBAGT8RIqP6aDUWmYaB+atKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
