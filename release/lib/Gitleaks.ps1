class Gitleaks {
    [int]$FindingCount
    [string]$FindingSummary
    [string]$ReportFile
    hidden [string]$WorkDir
    hidden [string]$ScanDir
    hidden [string]$ToolImage

    Gitleaks([object]$Settings) {
        $this.ToolImage = '{0}:{1}@{2}' -f $Settings.Require('CONTAINERS.GITLEAKS.NAME'), $Settings.Require('CONTAINERS.GITLEAKS.VERSION'), $Settings.Require('CONTAINERS.GITLEAKS.DIGEST')
        $this.WorkDir = (Get-Location).Path
        # Keep reports under the runner workdir so DinD can see the bind mount (not /tmp).
        $this.ScanDir = Join-Path $this.WorkDir 'artifacts/release-scan'
        if (-not (Test-Path $this.ScanDir)) { New-Item -ItemType Directory -Path $this.ScanDir -Force | Out-Null }
        $this.ReportFile = Join-Path $this.ScanDir 'gitleaks.json'
    }

    [string] Scan() {
        if (Test-Path $this.ReportFile) { Remove-Item $this.ReportFile -Force }
        $src = $this.WorkDir
        $report = $this.ReportFile
        # actions/checkout often puts gitdir one level above the workspace; mount the parent so git works in Docker.
        $mountRoot = Split-Path -Parent $src
        if (-not $mountRoot) { $mountRoot = $src }
        Write-Host "[+] gitleaks workdir=$src mount=$mountRoot report=$report"
        & docker run --rm `
            -e GIT_DISCOVERY_ACROSS_FILESYSTEM=1 `
            -v "${mountRoot}:${mountRoot}" `
            -w $src `
            $this.ToolImage `
            detect --source=$src --report-path=$report --report-format=json --no-banner
        $exit = $LASTEXITCODE
        if (-not (Test-Path $this.ReportFile)) {
            '[]' | Set-Content -Path $this.ReportFile -NoNewline
        }
        $this.FindingCount = $this.CountFindings($this.ReportFile)
        $this.FindingSummary = $this.SummarizeFindings($this.ReportFile)
        if ($exit -ne 0) { throw "[!] gitleaks failed (findings=$($this.FindingCount))" }
        return $this.ReportFile
    }

    hidden [int] CountFindings([string]$Report) {
        $data = Get-Content $Report -Raw | ConvertFrom-Json
        if ($data -is [array]) { return $data.Count }
        return 0
    }

    [string] SummarizeFindings([string]$Report) {
        if (-not (Test-Path $Report)) { return '' }
        $data = @(Get-Content $Report -Raw | ConvertFrom-Json)
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($f in $data) {
            $rule = [string]$f.RuleID
            if (-not $rule) { $rule = [string]$f.Description }
            $file = [string]$f.File
            $line = if ($f.StartLine) { ":$($f.StartLine)" } else { '' }
            $lines.Add(("$rule $file$line").Trim())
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCnSAMOtBFIAW+e
# e94nWC9rxju3djai0iYqnqvIvIrsVqCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIEWysTRm
# 72h2XGqQFW9/HD/op1ins8TyVGuNo/GfkEcyMAsGCSqGSIb3DQEBAQSCAgACOqWf
# +LwNM45AWwqec1kUHHf5Z0pCAeA7zXSunbbUd63C/t6xJceYOo4Tru5dbg0Zpt94
# nDW0USPZRzvRSaGK+BeSU7Hrnkn9uFwB769zr+tgH+LtgCBzLR+wH1eI8rdZgHFW
# c61djOyZVtPuYM8Sswt1+YoAZ0os729z1bh8RZnXXjO3aK85+4eOMV3yoTo7F+Yg
# QASHugaINgvrMqzEiSAFlAx2ayAzQb7xDpdNNEdhgzZ8NEDIAsBKKIjRebyGIGrZ
# +AjVl/WXrSESpSfarxyTFiRu3A8xwAVew1Eljw+ulhVAeK9MEHb9FdYE+Pn9yJRa
# Fc0LYp5I9zqYe60RlvwrYBPoD3QUKHSc/z1ryrGFwtYwHHNikI/e9bo30YMILEge
# mgOELO6udrJSyS4gnLQnNJoQJpByzpAfEh5EF+d8zV/F8QGw9klqP9TZWD1CX6Lz
# +DzLFUwnm1ntuI2u8m7Y7rsQ0yBn1Lo8GQ53kG5MIuuX6ejkFUxU5ZsV1HPk9+1Z
# uHVg8f/FVnneEai2dC3OP3ll0l0I6gat/hJ3B0GMFYOBkZbaBLJJMhFGEauMf5cL
# vcOxt1rzXSPlxbOHkNvqQEO0HK5op0UQgppEIlLczFvrKvzgVYk6Wex75M/5+keq
# QZFKtZ+MigQfOybj+U39uVYoJ2fQvZBns4IopqErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
