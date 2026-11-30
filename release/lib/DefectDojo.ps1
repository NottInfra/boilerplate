class DefectDojo {
    hidden [string]$Url
    hidden [string]$Token
    hidden [int]$EngagementId
    hidden [string]$ProjectName
    hidden [Http]$Http

    DefectDojo([object]$Settings, [object]$Project, [Http]$Http) {
        if (-not $Http) { throw '[!] DefectDojo requires Http' }
        if (-not $env:DEFECT_DOJO_API_TOKEN) { throw '[!] DEFECT_DOJO_API_TOKEN is required' }
        if (-not $env:DEFECT_DOJO_ENGAGEMENT_ID) { throw '[!] DEFECT_DOJO_ENGAGEMENT_ID is required' }
        $this.Http = $Http
        $inCluster = "$env:NETWORK" -eq 'cluster' -or "$env:GITHUB_ACTIONS" -eq 'true'
        $which = if ($inCluster) { 'CLUSTER' } else { 'PUBLIC' }
        $this.Url = ([string]$Settings.Require("ONPREM.ENDPOINTS.DEFECTDOJO.$which")).TrimEnd('/')
        $this.Token = $env:DEFECT_DOJO_API_TOKEN
        $this.EngagementId = [int]$env:DEFECT_DOJO_ENGAGEMENT_ID
        $this.ProjectName = $Project.Require('project')
    }

    [void] ImportScan([string]$Staging, [string]$ScanType, [string]$ReportFile, [string]$StepName) {
        if (-not (Test-Path $ReportFile)) { throw "[!] report missing: $ReportFile" }
        $title = "$($this.ProjectName)-$Staging-$StepName"
        $headers = @{
            Authorization = "Token $($this.Token)"
            Accept        = 'application/json'
        }
        $form = @{
            scan_type           = $ScanType
            test_title          = $title
            product_name        = $this.ProjectName
            engagement_name     = "$($this.ProjectName)-$Staging"
            engagement          = $this.EngagementId
            file                = Get-Item -LiteralPath $ReportFile
            active              = 'true'
            verified            = 'true'
            minimum_severity    = 'Info'
            auto_create_context = 'true'
            close_old_findings  = 'true'
        }
        Write-Host "[+] Defect Dojo import: $ScanType → $title"
        $r = $this.PostScan("$($this.Url)/api/v2/import-scan/", $headers, $form, $title)
        if (-not $r) {
            $r = $this.PostScan("$($this.Url)/api/v2/reimport-scan/", $headers, $form, $title)
        }
        if (-not $r) { throw '[!] Defect Dojo import failed' }
        if ($r.statistics) {
            Write-Host "[+] Defect Dojo: created=$($r.statistics.created) reactivated=$($r.statistics.reactivated)"
        }
    }

    hidden [object] PostScan([string]$Uri, [hashtable]$Headers, [hashtable]$Form, [string]$Title) {
        for ($i = 1; $i -le 3; $i++) {
            try {
                return $this.Http.Call(@{
                        Method     = 'POST'
                        Uri        = $Uri
                        Headers    = $Headers
                        Form       = $Form
                        TimeoutSec = 300
                    })
            }
            catch {
                $msg = $_.Exception.Message
                $code = 0
                if ($msg -match 'HTTP (\d{3})') { $code = [int]$Matches[1] }
                # uwsgi closes the socket after a long import even when the test was saved.
                if ($msg -match 'ResponseEnded|prematurely|502|Bad Gateway') {
                    if ($this.TestExists($Title)) {
                        Write-Host '[+] Defect Dojo import saved; HTTP body was truncated'
                        return @{ saved = $true }
                    }
                }
                if ($code -eq 400) { return $null }
                if ($i -lt 3 -and ($code -in 0, 502, 503, 504)) {
                    Write-Host "[i] Defect Dojo HTTP $code, retry $i/3"
                    Start-Sleep -Seconds (10 * $i)
                    continue
                }
                throw
            }
        }
        if ($this.TestExists($Title)) {
            Write-Host '[+] Defect Dojo import saved after retries'
            return @{ saved = $true }
        }
        return $null
    }

    hidden [bool] TestExists([string]$Title) {
        $headers = @{
            Authorization = "Token $($this.Token)"
            Accept        = 'application/json'
        }
        $uri = "$($this.Url)/api/v2/tests/?engagement=$($this.EngagementId)&limit=100"
        $r = $this.Http.Call(@{
                Uri        = $uri
                Headers    = $headers
                TimeoutSec = 60
            })
        foreach ($t in @($r.results)) {
            if ($t.title -eq $Title) { return $true }
        }
        return $false
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDTXe3ktXYQ3Qmy
# SCDrGxzX2SKkRZSd0e31CqpmuTR1/aCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIHi6u/dj
# wzEKVNGzcembXZ5ZsDWpbMRkG4d3BrY+gIb/MAsGCSqGSIb3DQEBAQSCAgCbebC8
# xP7GM5ii9PW3xbXF3HFOTLRq8gTfLXkYQWxhkV8rccBKniVig6LHjF1i3YDHkfrb
# ef08t29qxVQQrC0W3aDtCKH/ErgnyO2v48jiq8AY57yQ58l7wPgNp32pYnhLlrqN
# LdYXxXOue1EkiLDXQJ7Czh8dEiGckIpn6BhbC7hGg8pX+lDA31xbMJGhc0WbYgtP
# 8QQRNax+4bPeFpqvYbiBesT9LUmTdQdIM/MiUodmVVUl4Bfg39FuV+PBL05UOqX4
# eJQNsFiMfyPtc3XZ721HXYblwGkuBSuYBGm7u6lXFQjpddKcGb0VeYsD5ZO3UITI
# 8RooRQRLxyDjjfB/aqAFKFXdpM7dS8jmrUudRpL9m3c40TsRBh9drYC9oKIFUQSC
# EhaMKkQtzhk7gMNtjZcAhueSQkX/bWZCcrKe1o6XTTEHZ6A+FMUqobyUNuaGCFPE
# LREMRsliA3RRnf8Qu5ebuzVL0OVC2qA5f1suAIOUEyC6L78YJyBcdRvKcpg/Zzmq
# 1UQNRgp14Mxp+CXtAgRyxlgHJTDCjM2aS7i/vyO6LeKyb6/mREM0cNg5pF5ARYtd
# Mp+p6d9oS0CFeQb5wSvl2YSGgW2mgBIg9PVqB16FGT+hurpWSVeFNQBJNTncURbn
# nHSEzGLYLQuNFoTykY7GWQP1Cgckq3esyLWw5aErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
