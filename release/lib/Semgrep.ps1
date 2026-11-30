class Semgrep {
    [int]$FindingCount
    [string]$FindingSummary
    [string]$ReportFile
    hidden [string]$WorkDir
    hidden [string]$ScanDir
    hidden [string]$ToolImage

    Semgrep([object]$Settings) {
        $this.ToolImage = '{0}:{1}@{2}' -f $Settings.Require('CONTAINERS.SEMGREP.NAME'), $Settings.Require('CONTAINERS.SEMGREP.VERSION'), $Settings.Require('CONTAINERS.SEMGREP.DIGEST')
        $this.WorkDir = (Get-Location).Path
        # Keep reports under the runner workdir so DinD can see the bind mount (not /tmp).
        $this.ScanDir = Join-Path $this.WorkDir 'artifacts/release-scan'
        if (-not (Test-Path $this.ScanDir)) { New-Item -ItemType Directory -Path $this.ScanDir -Force | Out-Null }
        $this.ReportFile = Join-Path $this.ScanDir 'semgrep.json'
    }

    [string] Scan() {
        if (Test-Path $this.ReportFile) { Remove-Item $this.ReportFile -Force }
        $mountRoot = Split-Path -Parent $this.WorkDir
        if (-not $mountRoot) { $mountRoot = $this.WorkDir }
        Write-Host "[+] semgrep workdir=$($this.WorkDir) report=$($this.ReportFile)"
        & docker run --rm `
            -e GIT_DISCOVERY_ACROSS_FILESYSTEM=1 `
            -v "${mountRoot}:${mountRoot}" `
            -w $this.WorkDir `
            $this.ToolImage `
            semgrep scan --config p/ci --json --output $this.ReportFile --metrics=off $this.WorkDir
        $exit = $LASTEXITCODE
        # Semgrep exits 1 when findings exist; still require a report.
        if (-not (Test-Path $this.ReportFile)) { throw "[!] semgrep report missing: $($this.ReportFile) (exit=$exit)" }
        $this.FindingCount = $this.CountFindings($this.ReportFile)
        $this.FindingSummary = $this.SummarizeFindings($this.ReportFile)
        if ($exit -gt 1) { throw "[!] semgrep scan failed (exit=$exit findings=$($this.FindingCount))" }
        if ($this.FindingCount -gt 0) { throw "[!] semgrep findings=$($this.FindingCount)" }
        return $this.ReportFile
    }

    hidden [int] CountFindings([string]$Report) {
        $data = Get-Content $Report -Raw | ConvertFrom-Json
        if ($data.results) { return @($data.results).Count }
        return 0
    }

    [string] SummarizeFindings([string]$Report) {
        if (-not (Test-Path $Report)) { return '' }
        $data = Get-Content $Report -Raw | ConvertFrom-Json
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($r in @($data.results)) {
            $check = [string]$r.check_id
            $path = [string]$r.path
            $line = if ($r.start -and $r.start.line) { ":$($r.start.line)" } else { '' }
            $msg = [string]$r.extra.message
            if ($msg.Length -gt 80) { $msg = $msg.Substring(0, 77) + '...' }
            $bit = if ($msg) { "$check $path$line — $msg" } else { "$check $path$line" }
            $lines.Add($bit.Trim())
            if ($lines.Count -ge 10) { break }
        }
        if ($lines.Count -eq 0) { return '' }
        $text = ($lines -join '; ')
        $extra = $this.FindingCount - $lines.Count
        if ($extra -gt 0) { $text += "; +$extra more" }
        return $text
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBndDWrPU8jYf++
# tGNk+tKqcRMH7sxMCcLgZGhgW68SXaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEILgraTrN
# /2UBEEiDmxrzQvOeeCR788dPYyf0yGLoZtelMAsGCSqGSIb3DQEBAQSCAgAP+YIA
# RIfAxZbfWphPtuNMFDSyqlYYvb+bAKX1oXwLJGrDEqiMPDb6oTLhfUhvqvlaGAOH
# meDOW605zAWhHHJjJi3yvsA+tpwk1TyUOK6DeXMeNY1CWVIMbeXZbc+T5cBQrHSH
# RCd80qBy9sVdUiZPtq2K0DqJ+KY8FpkCgMeVThsJK1+Ao5MIRLn8QkOnAfsqBlGo
# aRwsXLmqlWEUJsCZTQ7MPb1XyhYkYyJFCDhmMFtBCz0o2FMyZI9fcfhnhvzODnuG
# kZrm85NJj5g3F3wG/5vw1WbupqGWwvGhO2FbYaAz/Ez8Gzgpu/kSV2VFyArH7Oyo
# MqsFARrqbp1gvfzBREEyDfPM+HEPNjhCarVjcIXq51NgVfPTrrSr7chlg6GjFDfZ
# f886yxOoPSDy1UwF4JwsPPaT4SKREVYPTsYcCEVjjh+VOISbsNvnaa7q3yLIJx61
# ZlLLWkQQfd7dHZTOjWGnm69deMmlZNZnbj+AKBjuAqsk/4KiFwWqmLMDlAam3fRQ
# Uzrz33Q1TPDHNFOsZup4fNS4JjhCm+gZz4bJjuWivxd+BpRwqnFSHUSsRiikzITi
# XWe/q9II1b/MIBWrJY04nltz3mZiiIg+Tz93nRreMHN6d8Y2+ritXyxslpxm+v8O
# aJ/cM7C+15zjN2Brwija/4IzJgMCs8Q2YfvB9qErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
