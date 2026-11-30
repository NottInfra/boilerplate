class Sonar {
    hidden [string]$Name
    hidden [string]$Root
    hidden [string]$Token
    hidden [string]$Url
    hidden [string]$WorkDir
    hidden [bool]$Gated
    hidden [string]$BaseBranch
    hidden [string]$Image
    [int]$FindingCount
    [string]$FindingSummary

    hidden [Http]$Http

    Sonar([object]$Settings, [object]$Project, [string]$Env, [Http]$Http) {
        if ($Env -notin @('live', 'test')) { throw '[!] env required: live|test' }
        if (-not $Http) { throw '[!] Sonar requires Http' }
        if (-not $env:SONAR_TOKEN) { throw '[!] SONAR_TOKEN is required' }
        $this.Http = $Http
        $this.Name = $Project.Require('project')
        $this.Root = (Get-Location).Path
        $this.Token = $env:SONAR_TOKEN
        $inCluster = "$env:NETWORK" -eq 'cluster' -or "$env:GITHUB_ACTIONS" -eq 'true'
        $which = if ($inCluster) { 'CLUSTER' } else { 'PUBLIC' }
        $this.Url = ([string]$Settings.Require("ONPREM.ENDPOINTS.SONAR.$which")).TrimEnd('/')
        $this.WorkDir = (Resolve-Path $this.Root).Path
        $this.Gated = $env:RELEASE_PIPELINE -eq 'gated'
        $branch = [string]$Project.Get("remotes.$Env.branch")
        if ([string]::IsNullOrWhiteSpace($branch)) { $branch = 'develop' }
        $this.BaseBranch = $branch
        $this.Image = '{0}:{1}@{2}' -f $Settings.Require('CONTAINERS.SONAR.NAME'), $Settings.Require('CONTAINERS.SONAR.VERSION'), $Settings.Require('CONTAINERS.SONAR.DIGEST')
    }

    hidden [string[]] ScannerArgs() {
        # Community Build rejects sonar.pullrequest.* (Developer Edition only).
        return @("-Dsonar.projectKey=$($this.Name)")
    }

    [void] Scan() {
        $props = Join-Path $this.Root 'sonar-project.properties'
        if (-not (Test-Path $props)) { throw "[!] sonar-project.properties missing in $($this.Root)" }

        $mode = if ($this.Gated) { 'pull-request' } else { 'branch' }
        Write-Host "[+] sonar-scanner workdir=$($this.WorkDir) mode=$mode"

        # --network host so the scanner container can reach the cluster Service (DinD shares the pod netns).
        & docker run --rm --network host `
            -e "SONAR_HOST_URL=$($this.Url)" `
            -e "SONAR_TOKEN=$($this.Token)" `
            -v "$($this.WorkDir):/usr/src" `
            -w /usr/src `
            $this.Image `
            @($this.ScannerArgs() + '-Dsonar.qualitygate.wait=true')

        $exit = $LASTEXITCODE
        try { $this.CollectFindings() }
        catch {
            if ($exit -ne 0) { throw '[!] sonar-scanner failed' }
            throw
        }
        if ($this.FindingCount -gt 0) {
            $detail = if ($this.FindingSummary) { $this.FindingSummary } else { '' }
            throw "[!] sonar findings=$($this.FindingCount) $detail"
        }
        if ($exit -ne 0) { throw '[!] sonar-scanner failed' }
    }

    hidden [void] CollectFindings() {
        $headers = @{ Authorization = "Bearer $($this.Token)" }
        $key = [uri]::EscapeDataString($this.Name)
        $issues = $this.Http.Call(@{
                Uri     = "$($this.Url)/api/issues/search?componentKeys=$key&resolved=false&ps=10&s=SEVERITY"
                Headers = $headers
            })
        $this.FindingCount = [int]$issues.total
        $gate = $this.Http.Call(@{
                Uri     = "$($this.Url)/api/qualitygates/project_status?projectKey=$key"
                Headers = $headers
            })
        $status = [string]$gate.projectStatus.status
        if ($status -eq 'OK' -or $status -eq 'NONE' -or [string]::IsNullOrWhiteSpace($status)) {
            $this.FindingSummary = ''
            $this.FindingCount = 0
            return
        }
        $bits = [System.Collections.Generic.List[string]]::new()
        foreach ($c in @($gate.projectStatus.conditions)) {
            if ($c.status -eq 'ERROR') { $bits.Add("$($c.metricKey)=$($c.actualValue)") }
        }
        foreach ($i in @($issues.issues)) {
            $sev = [string]$i.severity
            $rule = [string]$i.rule
            $msg = [string]$i.message
            if ($msg.Length -gt 80) { $msg = $msg.Substring(0, 77) + '...' }
            $comp = [string]$i.component
            if ($comp -match ':([^:]+)$') { $comp = $Matches[1] }
            $line = if ($i.line) { ":$($i.line)" } else { '' }
            $bits.Add(("$sev $rule $comp$line — $msg").Trim())
            if ($bits.Count -ge 12) { break }
        }
        $this.FindingSummary = if ($bits.Count -gt 0) { ($bits -join '; ') } else { $status }
        if ($this.FindingCount -eq 0) { $this.FindingCount = 1 }
        $extra = $this.FindingCount - (@($issues.issues).Count)
        if ($extra -gt 0 -and $this.FindingSummary) {
            $this.FindingSummary += "; +$extra more"
        }
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAPWDzudOxGFZbJ
# GtcaShHgH5aINix6dVUl2r5Jt0goPaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIJBCCeqK
# Lpu+ntaNoD4Nf5QLMSmnntJf8Z06j40FvTgeMAsGCSqGSIb3DQEBAQSCAgBIeg3C
# F9draDBhclCQqlzkoNqJyGNpajEH7fr66PZ29109EuzyeDhAMWsGOlmNEpudhqYw
# yWJAGeZkGSm4bB6jLKohvGHNsbUTTUj0B0rtZUhhWy844CfR1FUZFnsrzPLwlG0I
# NWdLDuc4eBpdz97Jr88pFtuYftF7MtyLwxYxq4CbBu4LHgYWrZGPlCgc4tC8gv9g
# lCPHjl3LTagPMDCzJ8+YUpyMOxgKil2oeNVX9gIMS/I27eR6ArVOQkBnoaxyIKVY
# Dq6y/8pVop2aIayFZ3MBnMCy1s83crBhDGwvsqgQfobHEgdirRdztAFD0d7pX/nM
# PrzL/BfwfvO929pJqc862K/TnUZXAT4RaR5eOCstfayMhQm/m8KWgcgFAbKpIqoq
# 5/3irmld2elMeSmWSg343QiF/FdFvWNPusmtfIsO1yK+wTgtzNNMH5kd4GiP6+DT
# op5C3KsplPC9ltkmpSB1RtbC3UG4MleYojnqun2cugD/BBfmK2UtVJ6VDet6rmE9
# wvr+WzljSWqkyXPNgApP7nmBP3DC11pl5eTl7UGnNcgx/ZoEJoZs4MetSYjLr8bO
# Jbdgyj3UnEOEFzXhYXqxXGcbM6EqQr4wAtfO1OLgisJBX+CdiQqmfTL6co17Hzlt
# Q6QSROU1SNkUzHqiBqH8Xg84eAkWfd/mCbNFcKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
