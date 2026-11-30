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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCC4mGgy6E/mxdjc
# U+xWq1mEd7rOd6zxkVVqRDJDlMk626CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEINlJt0Li
# gY/unZ1IDI06FNt5zshyK8a5IDK1MGl/E4AGMAsGCSqGSIb3DQEBAQSCAgASdpox
# TtLw304qVFD5izyqWeatu2ZSQPMpgOjlOLnDW48sDB2jEz2LpTTHsrL/5Sa0yyKE
# 1JRyARSQBKeDiatEBeHnRG8vrg59mRWFTBUIBgFluNdSdU8dy4PWeqUgXVWRmq3P
# vykjcVFQO6ow2AdZe+hK2uX4ymZVLTiydhP4wK+aytzdPaDAURaI6Hwzf6NrzvII
# gbX8uPalwDCE9EbCd6SwOhCRA64NbwXuKsrltud19lw5TV6XaWIhX3KcEc1p1AuT
# kJd5pWsroMcwsEJxr45LmTVuaAfTTO2utFYOwYv3flu9pvAD0sg7Q8AUoBB+FojW
# aIw7usV+8S501gPu8h648G8gM3k90I1j0CV4M79oTEQnbg/D7rp7jY+/G/VzYo6C
# aP+hxQyNggCs20iq4iN1pFdBCWaAG31lwVutX8hH6nm95GAA1KeEQGZd4D0k+8rZ
# Xo4QKdxEWzwDhLxPaAhbqW0eolcj0CepJNkCOXt/1Njnzkci69x/glTHwyNazjOx
# 1XJDInV6BOZ67qQ1ObNPw9KLhvbJUfJGn7cKJi6Y81gqoyl4r+jGAchHvhmLth0R
# 2oDX1qwVKvUs1HRjO5lD+U159FG8TFskn1i9aBfVpJlRVUIpPVW4tp2JSO5E3AQG
# QcIEc5cYLNl5ou1YpB6vp6rzrnZr9teKVKhwwqErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
