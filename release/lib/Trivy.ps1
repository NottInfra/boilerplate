class Trivy {
    [int]$FindingCount
    [string]$FindingSummary
    [string]$ReportFile
    hidden [string]$Image
    hidden [string]$ToolImage
    hidden [string]$ScanDir
    hidden [string]$CacheDir

    Trivy([object]$Settings, [object]$Release) {
        if ([string]::IsNullOrWhiteSpace([string]$Release.Image)) { throw '[!] release image is required' }
        $this.Image = [string]$Release.Image
        $this.ToolImage = '{0}:{1}@{2}' -f $Settings.Require('CONTAINERS.TRIVY.NAME'), $Settings.Require('CONTAINERS.TRIVY.VERSION'), $Settings.Require('CONTAINERS.TRIVY.DIGEST')
        $dirPath = Join-Path ([System.IO.Path]::GetTempPath()) 'release-scan'
        if ($env:ARTIFACT_DIR) {
            $dirPath = (New-Item -ItemType Directory -Path $env:ARTIFACT_DIR -Force).FullName
        }
        $this.ScanDir = $dirPath
        $this.CacheDir = Join-Path ([System.IO.Path]::GetTempPath()) 'trivy-cache'
        foreach ($dir in @($this.ScanDir, $this.CacheDir)) {
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        }
        $this.ReportFile = Join-Path $this.ScanDir 'trivy.json'
    }

    [string] ScanImage() {
        & docker run --rm `
            -v '/var/run/docker.sock:/var/run/docker.sock' `
            -v "$($this.CacheDir):/root/.cache/trivy" `
            -v "$($this.ScanDir):$($this.ScanDir)" `
            $this.ToolImage image `
            --scanners vuln `
            --severity HIGH,CRITICAL `
            --format json `
            --output $this.ReportFile `
            --exit-code 1 `
            $this.Image
        $exit = $LASTEXITCODE
        if (-not (Test-Path $this.ReportFile)) { throw "[!] trivy report missing: $($this.ReportFile)" }
        $this.FindingCount = $this.CountFindings($this.ReportFile)
        $this.FindingSummary = $this.SummarizeFindings($this.ReportFile)
        if ($exit -ne 0) { throw "[!] trivy scan failed (findings=$($this.FindingCount))" }
        return $this.ReportFile
    }

    hidden [int] CountFindings([string]$Report) {
        $data = Get-Content $Report -Raw | ConvertFrom-Json
        $count = 0
        foreach ($r in @($data.Results)) {
            if ($r.Vulnerabilities) { $count += @($r.Vulnerabilities).Count }
        }
        return $count
    }

    [string] SummarizeFindings([string]$Report) {
        if (-not (Test-Path $Report)) { return '' }
        $data = Get-Content $Report -Raw | ConvertFrom-Json
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($r in @($data.Results)) {
            foreach ($v in @($r.Vulnerabilities)) {
                $pkg = [string]$v.PkgName
                $ver = if ($v.InstalledVersion) { "@$($v.InstalledVersion)" } else { '' }
                $lines.Add(("$($v.Severity) $($v.VulnerabilityID) $pkg$ver").Trim())
                if ($lines.Count -ge 10) { break }
            }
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCsBrppXus1I/FD
# dbQC8KMYyK8m3Xi3b8/VpJDirSrS/6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIJHtFii7
# spzsiYkCrcEvh5ufz2NQgIGfudOuVoCE8UZjMAsGCSqGSIb3DQEBAQSCAgCDgJo0
# rNYuCRhUY01ayLUPer5186PNMmmmaXCWvl79dEJK53IyXe8vlr4+xe5gMFlHbpWi
# orEqiD32CzxBwe1GYCbikiVEXHPHbVxKqe8NBylgPXCrtHgB3Rttt4uTmJ4qD7NU
# VX5lRdzqFHYQeZrlEB1fk6Jz5N0ppRgsgpWXghkW7uXOP0zRDWaFAhFxIAyzp+dZ
# uno5J8lbyq9DF+fyPOzGZb1+PgPuITPw70dIruObuuwf9d0Kx3fulq/pPE7viB4F
# BbjMVAO6vayHb7AZAfYAEBbVbcAY++hrb1s7n43zLMPgd4Tv/ug1TkLHqCVVe0NF
# 2mvixBatguCeY3oRJdUm6E4STwAFRf0+bfjnVbj1xtm7Jl/lx3tLBJ0NaYEM8vw4
# e6SkztTzpVkTCLGoyLU6jPfZIvILsfVCDFD0GSx/E6p5s6xvjb8MEhdwlnrTM2H9
# m45m6PxyWoLLdgT+udhttIksP0Tei9oqp3SCbqD+riWbzbYOdkMpFrnTnL4GAF3K
# rMD+oQ4TMwd7gvDmioC0DZIMJPeuF0OgsNQhk5L8JUIZQa12QhqSm5FlbCQdXmfT
# twMj95QlwXYZYyV81coChRWBp2mvPJi14reJLZEcu8ABY/TucyFrgagWbnijsvfT
# Z3lnolcJAMR1kw2crOy/FIjNIAagu3lsxF84h6ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
