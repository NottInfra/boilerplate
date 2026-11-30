class Grype {
    [int]$FindingCount
    [string]$FindingSummary
    [string]$ReportFile
    hidden [string]$ScanDir
    hidden [string]$ToolImage

    Grype([object]$Settings) {
        $this.ToolImage = '{0}:{1}@{2}' -f $Settings.Require('CONTAINERS.GRYPE.NAME'), $Settings.Require('CONTAINERS.GRYPE.VERSION'), $Settings.Require('CONTAINERS.GRYPE.DIGEST')
        $dirPath = Join-Path ([System.IO.Path]::GetTempPath()) 'release-scan'
        if ($env:ARTIFACT_DIR) {
            $dirPath = (New-Item -ItemType Directory -Path $env:ARTIFACT_DIR -Force).FullName
        }
        $this.ScanDir = $dirPath
        if (-not (Test-Path $this.ScanDir)) { New-Item -ItemType Directory -Path $this.ScanDir -Force | Out-Null }
        $this.ReportFile = Join-Path $this.ScanDir 'grype.json'
    }

    [string] Scan() {
        $sbom = Join-Path $this.ScanDir 'sbom.cyclonedx.json'
        if (-not (Test-Path $sbom)) { throw "[!] grype sbom missing: $sbom (run syft first)" }
        Write-Host "[+] grype sbom=$sbom"
        docker run --rm -v "$($this.ScanDir):$($this.ScanDir)" $this.ToolImage "sbom:$sbom" -o "json=$($this.ReportFile)"
        if ($LASTEXITCODE -ne 0) { throw '[!] grype scan failed' }
        if (-not (Test-Path $this.ReportFile)) { throw "[!] grype report missing: $($this.ReportFile)" }
        $this.FindingCount = $this.CountFindings($this.ReportFile)
        $this.FindingSummary = $this.SummarizeFindings($this.ReportFile)
        $report = $this.ReportFile
        return $report
    }

    hidden [int] CountFindings([string]$Report) {
        $matches = @(Get-Content $Report -Raw | ConvertFrom-Json | Select-Object -ExpandProperty matches -ErrorAction SilentlyContinue)
        if ($matches) { return $matches.Count }
        return 0
    }

    [string] SummarizeFindings([string]$Report) {
        if (-not (Test-Path $Report)) { return '' }
        $matches = @(Get-Content $Report -Raw | ConvertFrom-Json | Select-Object -ExpandProperty matches -ErrorAction SilentlyContinue)
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($m in $matches) {
            $sev = [string]$m.vulnerability.severity
            $id = [string]$m.vulnerability.id
            $pkg = [string]$m.artifact.name
            $ver = if ($m.artifact.version) { "@$($m.artifact.version)" } else { '' }
            $lines.Add(("$sev $id $pkg$ver").Trim())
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCy1do52AghruRy
# 4LumU9EMH2ms3edHMVNiFrxAx4qXr6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIPsL7hii
# xFfXBQXJqx+tgF7jWw1ql4+27bs2SFXH7ExYMAsGCSqGSIb3DQEBAQSCAgCdqakV
# ZAjHuOX5a7hmPM0RE55uImT5E/U6BaxB8ljqGufdufxWkTP6I5fMNmTgETJUS9fI
# gykYayn/6ubCiCTF0+AiLlvkUhdDMYF3V/9z9UZcru0IXXfFv54XJGGkuIVXf6do
# 4kS11q+QmAs06SNOt5SUk7wKuIefu8SqPj449I0sVaXhm/JJGOpzdrCIP8dXadMC
# Sth26G2r4wa5b0aLMAe85gFNLy7eYD6D1zOw1ypmIxZX4EJyFJXCENaeBawTVvtu
# gL+nkIzBZDx0BEVnlNhR5ZME4PaWj2mBMlCwKO1Oo74AD48Ql1mp9cRwB05cl1px
# waQsTJnfjFQzNsH1tERHK4nOpMr7CdnF0qhFImAAmaqWvjKzdOBTPrX7qk/B9ACM
# 7q1N3mfsZ+WW0CloGwZeyliDzBNpgF2VM3sNkgvYq2BxmQXbOpcK3ydm3FRvmVwN
# ki56Rr32pp4Ch36q6NF706ZfdNrHXac/ztE5prIYvnn17qVZkdmH19B5bZDo1nbU
# w58TcvkEeunv4WR2w6iZYG4D0U1LY1lYL22MZX8EYIJCOXxAnorqZZJgDW7WkZjv
# 0AhJuAGmnGB1ilu2G9Xd7Y/vecWwFFDtQ3yMDrgziz+laNipLP0aJB+pmMd8sYJO
# vMlbO6cBM/FS1abMpinWsns4C6Tn7MaSPlcpw6ErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
