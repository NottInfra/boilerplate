class Syft {
    [int]$FindingCount
    [string]$FindingSummary
    [string]$ReportFile
    hidden [string]$Image
    hidden [string]$ToolImage
    hidden [string]$ScanDir

    Syft([object]$Settings, [object]$Release) {
        if ([string]::IsNullOrWhiteSpace([string]$Release.Image)) { throw '[!] release image is required' }
        $this.Image = [string]$Release.Image
        $this.ToolImage = '{0}:{1}@{2}' -f $Settings.Require('CONTAINERS.SYFT.NAME'), $Settings.Require('CONTAINERS.SYFT.VERSION'), $Settings.Require('CONTAINERS.SYFT.DIGEST')
        $dirPath = Join-Path ([System.IO.Path]::GetTempPath()) 'release-scan'
        if ($env:ARTIFACT_DIR) {
            $dirPath = (New-Item -ItemType Directory -Path $env:ARTIFACT_DIR -Force).FullName
        }
        $this.ScanDir = $dirPath
        if (-not (Test-Path $this.ScanDir)) { New-Item -ItemType Directory -Path $this.ScanDir -Force | Out-Null }
        $this.ReportFile = Join-Path $this.ScanDir 'sbom.cyclonedx.json'
    }

    [string] ScanImage() {
        Write-Host "[+] syft image=$($this.Image)"
        docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$($this.ScanDir):$($this.ScanDir)" $this.ToolImage $this.Image -o "cyclonedx-json=$($this.ReportFile)"
        if ($LASTEXITCODE -ne 0) { throw '[!] syft scan failed' }
        if (-not (Test-Path $this.ReportFile)) { throw "[!] syft report missing: $($this.ReportFile)" }
        $this.FindingCount = $this.CountFindings($this.ReportFile)
        $this.FindingSummary = $this.SummarizeFindings($this.ReportFile)
        $report = $this.ReportFile
        return $report
    }

    hidden [int] CountFindings([string]$Report) {
        $doc = Get-Content $Report -Raw | ConvertFrom-Json
        if ($doc.vulnerabilities) { return @($doc.vulnerabilities).Count }
        return 0
    }

    [string] SummarizeFindings([string]$Report) {
        if (-not (Test-Path $Report)) { return '' }
        $doc = Get-Content $Report -Raw | ConvertFrom-Json
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($v in @($doc.vulnerabilities)) {
            $sev = [string]$v.ratings[0].severity
            if (-not $sev) { $sev = [string]$v.severity }
            $id = [string]$v.id
            $desc = [string]$v.description
            if ($desc.Length -gt 60) { $desc = $desc.Substring(0, 57) + '...' }
            $bit = if ($desc) { "$sev $id — $desc" } else { "$sev $id" }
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBxJJrDBx/l9s4z
# t/abpvE/oR8azFVOaHWY+PaYlNmDGKCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIGOCzcMe
# 3LdjrSR2NP70F1j4Oxn6bQzmiw1R5ZHNaDrdMAsGCSqGSIb3DQEBAQSCAgACRgim
# 444SSWv6Bp4tmLXJrUPr6iXqVnNAfiii8HhaGUXv7Acz6cypulBwYCzMSKp4F6a7
# PKryRrrpbJaX15skms7655vlMjY+GPbfSGCSG4OD13EUcDbZzps8wBqaeB8tFk1d
# FJ2LmdXQPQ/VaJRFLtUovV7HR2tOvaLJml48v7UC49pFSJMsnqo9JLcijnK+2B5q
# //9/NBk4d6HZD1b8nKY5dY6YambYX6X1/GyWSKUg5DcFIa3Ejh6phk11Kjo9kNdl
# f4JLv1M9mIX/AKEkOxgUitPIs8CHSwbqvlcBRXTZCd0zeJB7+MU8D7cpgpSMeIHm
# IVcv22z3Wno+YuVJx/hxDSjWvvo/wURHfTbN3k3+dM93QTtNeid1Bk5PONWfEAmt
# I9s1IYdqTSLam4bOlRvaTqNpMowZgimPDCGvEqbls+9GXbr2LHgf+W6uy8jkreu6
# jzhbtBrOW4l2A75YUiwPTd/aLr7B1mcwJ+oZlo4tHH8Jq6sHgjMzNA+6xkN42FaH
# L+oudVTFn+K72GxDsoWRNY5PGP7qAnw/xkyJEm2gnzLWLcgpOeWmxfrUGR6WFCug
# RauUajpKhqG7bFtky5+b609VClq5o6rtK/vmAUPdw75o1pL4j4nj3+89GrCVngtm
# prqVAKOHmV1gP1phV2AU6toEjbygQBVuZLBCLaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
