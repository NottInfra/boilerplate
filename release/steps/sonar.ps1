#!/usr/bin/env pwsh
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../lib/Yaml.ps1"
. "$PSScriptRoot/../lib/Sonar.ps1"
. "$PSScriptRoot/../lib/OpenSearch.ps1"
. "$PSScriptRoot/../lib/AlertManager.ps1"

$staging = $args[0]
if (-not $staging) { throw '[!] staging required: live|test' }

$project = [Yaml]::new((Join-Path (Get-Location) 'project.cfg'))
$settings = [Yaml]::new((Join-Path (Get-Location) 'settings.cfg'))
$os = [OpenSearch]::new($settings, $project, $staging)
$os.Step('sonar', 'started')

$sonar = [Sonar]::new($settings, $project, $staging)
$err = $null
try {
    $sonar.Scan()
}
catch {
    $err = $_
}
if ($sonar.FindingCount -gt 0) {
    $summary = if ($sonar.FindingSummary) {
        "sonar found $($sonar.FindingCount) finding(s): $($sonar.FindingSummary)"
    }
    else {
        "sonar found $($sonar.FindingCount) finding(s)"
    }
    [AlertManager]::new($settings, $project).Alert($summary, 'warning', 'ReleaseAlert', $project.Require('project'))
}
if ($err) {
    $os.Step('sonar', 'failed', @{ error = $err.Exception.Message; finding_count = $sonar.FindingCount })
    throw $err
}
$os.Step('sonar', 'succeeded')

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCrbBDYezhFP6pw
# +gmeTQpS6dAJL+OXpjqw5CO4hRh26KCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIHxl2OND
# dgtg+hTREISI2gxfJl1QC5LNntdLm5YGOyizMAsGCSqGSIb3DQEBAQSCAgAKSRWm
# LzDFxGLRnvXdxjJAzgQnbpKEDX7HNADE1KnKdvt+QnpNXNh0ZM9vwoC+9iYqi88l
# e/60TRmheDhfilxtfQV0+6K5bZEqxjhdyNrhZsrGK1wNGwQ2B02hSlTEmEev3nPI
# GyfERWeCOZLyavGRiOWshRgvuSQA/FVSobfuMCLUW0V4c4W4WC8VC7AIQ+uzEt8S
# CKEQm9z3mumJC19NgvVdkDu7YEebfpOG0k6cva+1v6L0NED57OIlzGsyyNTqtVRy
# iYVV5vGqxD75F1/oiPhUphy+HvuryklunTZau3qklJ4MwG7dIxTJ40qsZyp0xn1A
# ujiHGpxDal97uhbnnVPyw+wtRjHfqymM2vwrud1TUCrgnZll/xjUSs2wiBjIx3BB
# BwPSnDhK2QxaqEYfW4phEhakOtOFQji9N0AJexNWIE00zrfBrW97l7FLfEj35j24
# xrHc9R5gV3G9ouwMfq6xLCkg/NgRSuY6exg7frPD5nKZSTbNStD5qYFTV7d8HymT
# 39QYOt1Nz/C3F7AkTcS2Y5TedJySK4cBilWqlNXQf58FMAoZt4HqoCAE+PkVtiuL
# 3/nkjWwWuwzLR8vwP6tr9tYKH2mY8twhXX0308N2I2MDiLnt3z0YrC+1tZUwVneM
# 4tMtUmWtwYAKw8HFBdODO2nop3O4LAnpgFxh9qErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block

# SIG # Begin signature block
# MIIG2AYJKoZIhvcNAQcCoIIGyTCCBsUCAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAUGNkEJn3WfyE2
# 6R8Ybpr2hcsSszfDDlm38SufpeOIraCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# ezJPirlP+IxtyaFnz10xggLaMIIC1gIBATA1MCAxHjAcBgNVBAMTFU5vdHRJbmZy
# YSBJbnRlcm5hbCBDQQIRAJ+3kgs9xEf29AuWMV/z48gwCwYJYIZIAWUDBAIBoHww
# EAYKKwYBBAGCNwIBDDECMAAwGQYJKoZIhvcNAQkDMQwGCisGAQQBgjcCAQQwHAYK
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIKddxMwX
# 8NjPIGPMB6RW3GFjBuyOpBu1TayUV+pUi46nMAsGCSqGSIb3DQEBAQSCAgADrFcV
# q7v0akjSXGImYK1n1ucQasqYvolADDxa37QK4talxN/vD7Be1CRs2h8G7rC1B+Ca
# vIuJX7ML0yGX1ba+WaxNKed7ryxt6Rwy04vQnw/CqhyM1l3R5uxvoay3BkPMcbvv
# 3fR4pe8e5JcWKAZWFflpr1dUa1e6u4jgZuuIl/epyUtbGwkanFKzUezbJJDW4mzZ
# ow1WvkTaoSFHrwpP4IVSzdl4TAAaKXmcNVVDEaUjTSuy2jtl6f5bjC4EBrkgBisY
# 4rGpXRJyyqC//4klwERVvvtMgpUWWsOg0osUJIOGWEoNEd8jHJetQWWSYabdW+tv
# MFqjiP7l4iao/9PP5YSULG8sxuGNM8cvm2T/Yh1f+tu096SPLZ0Cvjev4b5j05/L
# Cj8z7gtMmKRdfSkqC/m0WLuwj0wJqnETPFBCgEbpf9VSgLBZoeIopKzCCNxFYXzK
# Y7vkoZfWhAJCAbrLLSTz1wBtOgMOM0o052o5czd/K85AnAk2dUjqZTIaFNxoRheH
# SVXcUgIAl2yX+SXrrBQh8GrO6bd/5HBkNyOF4DmH8pFg3tF3cCvs+q3r0g8TAR+v
# yX+bGDrLirbap/QErp1iE34CwFdNnfrqncD4t9rcgwhj8y1CJHxI6+RNlBoRiK8c
# cEqlwdoIYJRhl3IYP9SBYe+vuz0pXXFPJYO9tg==
# SIG # End signature block
