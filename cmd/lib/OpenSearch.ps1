class OpenSearch {
    [string]$Url
    [string]$PinnedPublicUrl = 'https://opensearch.nottinfra.co.uk'
    [Env]$Env
    [Yaml]$Project
    [string]$Stream
    hidden [Http]$Http
    hidden [hashtable]$AuthHeaders
    hidden [int]$TimeoutSec = 30

    OpenSearch([Env]$Env, [Yaml]$Project, [string]$Stream, [Http]$Http) {
        if (-not $Env) { throw '[!] OpenSearch requires Env' }
        if (-not $Project) { throw '[!] OpenSearch requires project.cfg' }
        if ([string]::IsNullOrWhiteSpace($Stream)) { throw '[!] stream required' }
        if (-not $Http) { throw '[!] OpenSearch requires Http' }
        $this.Env = $Env
        $this.Project = $Project
        $this.Stream = $Stream
        $this.Http = $Http
        $opensearchUrl = $this.Env.Get('OPENSEARCH_URL')
        if (-not [string]::IsNullOrWhiteSpace($opensearchUrl)) { $this.Url = $opensearchUrl.TrimEnd('/') }
        $this.AuthHeaders = $this.BuildAuthHeaders()
    }

    hidden [hashtable] BuildAuthHeaders() {
        $user = $this.Env.Get('OPENSEARCH_USER')
        $pass = $this.Env.Get('OPENSEARCH_PASSWORD')
        if ([string]::IsNullOrWhiteSpace($user) -or [string]::IsNullOrWhiteSpace($pass)) {
            return @{}
        }
        $token = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${user}:${pass}"))
        return @{ Authorization = "Basic $token" }
    }

    hidden [hashtable] Headers() {
        return $this.Headers(@{})
    }

    hidden [hashtable] Headers([hashtable]$Extra) {
        $h = @{}
        foreach ($k in $this.AuthHeaders.Keys) { $h[$k] = $this.AuthHeaders[$k] }
        if ($Extra) {
            foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }
        }
        return $h
    }

    [void] Ensure() {
        if (-not $this.Url) { throw '[!] OPENSEARCH_URL is required' }
        $template = @{
            index_patterns = @("$($this.Stream)*")
            data_stream    = @{}
            priority       = 10000
            template       = @{ mappings = @{ dynamic = $true } }
        } | ConvertTo-Json -Depth 10 -Compress

        Write-Host "== OpenSearch: $($this.Url) =="
        Write-Host "== index template ($($this.Stream)) =="
        $this.Http.Call(@{
                Method      = 'PUT'
                Uri         = "$($this.Url)/_index_template/$($this.Stream)"
                Headers     = $this.Headers()
                Body        = $template
                ContentType = 'application/json'
                TimeoutSec  = $this.TimeoutSec
            }) | Out-Null

        Write-Host "== bootstrap document → $($this.Stream) =="
        $doc = (@{
                '@timestamp'             = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
                event                    = 'import_bootstrap'
                'deployment.environment' = $this.Env.Name
            } | ConvertTo-Json -Compress)
        $this.Http.Call(@{
                Method      = 'POST'
                Uri         = "$($this.Url)/$($this.Stream)/_doc?refresh=wait_for"
                Headers     = $this.Headers()
                Body        = $doc
                ContentType = 'application/json'
                TimeoutSec  = $this.TimeoutSec
            }) | Out-Null

        Write-Host '== data stream =='
        $this.Http.Call(@{
                Method     = 'GET'
                Uri        = "$($this.Url)/_data_stream/$($this.Stream)"
                Headers    = $this.Headers()
                TimeoutSec = $this.TimeoutSec
            }) | Out-Null
    }

    [void] Step([string]$Script, [string]$Status) {
        $this.Step($Script, $Status, @{})
    }

    [void] Step([string]$Script, [string]$Status, [hashtable]$Extra) {
        if (-not $Extra) { $Extra = @{} }
        if (-not $this.Url) { return }
        $fields = [ordered]@{
            event                    = 'cmd_step'
            'deployment.environment' = $this.Env.Name
            cmd                      = @{
                script = $Script
                status = $Status
            }
            project                  = $this.Project.Require('project')
        }
        foreach ($k in $Extra.Keys) { $fields[$k] = $Extra[$k] }
        $doc = [ordered]@{ '@timestamp' = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
        foreach ($k in $fields.Keys) { $doc[$k] = $fields[$k] }
        $body = ($doc | ConvertTo-Json -Depth 20 -Compress)
        try {
            $this.Http.Call(@{
                    Method      = 'POST'
                    Uri         = "$($this.Url)/$($this.Stream)/_doc"
                    Headers     = $this.Headers()
                    Body        = $body
                    ContentType = 'application/json'
                    TimeoutSec  = $this.TimeoutSec
                }) | Out-Null
        }
        catch {
            Write-Host "[!] OpenSearch cmd log failed ($($this.Stream)): $($_.Exception.Message)"
        }
    }

    [void] ApplyAlertingMonitors() {
        if (-not $this.Url) { throw '[!] OPENSEARCH_URL is required' }
        if (-not (Test-Path 'alerts/opensearch.json')) { throw '[!] Missing alerts/opensearch.json' }
        Write-Host "== OpenSearch alerting monitors: $($this.Url) (ENV=$($this.Env.Name)) =="
        $raw = Get-Content 'alerts/opensearch.json' -Raw
        $raw = $raw -replace '__ENV__', $this.Env.Name -replace '__PROJECT__', $this.Project.Require('project')
        $monitors = $raw | ConvertFrom-Json
        foreach ($monitor in @($monitors)) {
            $logicalId = [string]$monitor.id
            $name = [string]$monitor.name
            Write-Host "   → $logicalId ($name)"
            $bodyObj = $monitor | Select-Object * -ExcludeProperty id
            $body = $bodyObj | ConvertTo-Json -Depth 40 -Compress
            $existingId = $this.FindMonitorIdByName($name)
            if ($existingId) {
                $this.Http.Call(@{
                        Method      = 'PUT'
                        Uri         = "$($this.Url)/_plugins/_alerting/monitors/$existingId"
                        Headers     = $this.Headers()
                        Body        = $body
                        ContentType = 'application/json'
                        TimeoutSec  = $this.TimeoutSec
                    }) | Out-Null
                Write-Host "[+] OpenSearch monitor updated: $logicalId ($existingId)"
            }
            else {
                $created = $this.Http.Call(@{
                        Method      = 'POST'
                        Uri         = "$($this.Url)/_plugins/_alerting/monitors"
                        Headers     = $this.Headers()
                        Body        = $body
                        ContentType = 'application/json'
                        TimeoutSec  = $this.TimeoutSec
                    })
                $newId = [string]$created._id
                Write-Host "[+] OpenSearch monitor created: $logicalId ($newId)"
            }
        }
    }

    hidden [string] FindMonitorIdByName([string]$Name) {
        $search = (@{
                query = @{ match_phrase = @{ 'monitor.name' = $Name } }
                size  = 1
            } | ConvertTo-Json -Depth 10 -Compress)
        try {
            $r = $this.Http.Call(@{
                    Method      = 'POST'
                    Uri         = "$($this.Url)/_plugins/_alerting/monitors/_search"
                    Headers     = $this.Headers()
                    Body        = $search
                    ContentType = 'application/json'
                    TimeoutSec  = $this.TimeoutSec
                })
        }
        catch {
            $msg = $_.Exception.Message
            if ($msg -match 'opendistro-alerting-config|alerting-config') {
                throw '[!] OpenSearch Alerting is not initialized (missing .opendistro-alerting-config). Enable/install the alerting plugin, then retry.'
            }
            throw
        }
        $hits = @()
        if ($r -and $r.hits -and $r.hits.hits) { $hits = @($r.hits.hits) }
        if ($hits.Count -eq 0) { return '' }
        return [string]$hits[0]._id
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDsI107GUC2dTsj
# oDNhP+8OPSfbyawULEwuvUqQ/FGU6aCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIF/m5ipV
# 59L/5fpI5L1r6LrZivCSaBcV+3hPtROg4IuSMAsGCSqGSIb3DQEBAQSCAgABdJI5
# fJALvnGi1UktWVdTpoVL6WZR6846h+MlH3FjYhM32asvSyvyJAxqgPnXxTKSw2El
# eXc3fuqbofAKm338hFN6TAkHZCQVPIcOyAzZuruv+RkRGuGxyVUVBE5v4r1vgVAk
# 9pAfGxNt9aCqQm8xIowRdts0de8yuwecFVUJN/LhNQ8Z8CKh+NaroicwlXjRcwxC
# dKneL2dIo9B6wqeyg/j5nlPFGMJo86TyTBwJ3TOwup8+gasiOWULGFvJ15oOwtWY
# yb21m2/gvZKOVCoZtxCIodsf6TszC5JOWwq0xoeLZGqdtePalbRHIvNuQNgftOJr
# mVXdRxQsJmy1yy1aoM+Q+w2VihHHEJqfrC0cR1Z2m1d0/gq6oZQMmzrY6HBqol3/
# gLFQTfgaX+rgoflF7CJkKbZbsh5S+VeBzEz5n1YxYKoR1asI2nQbza0q2OSnVxFe
# 5bQ4HZmS1buPyAVdx3ymAxZZ8Ielz9j0u6GmIAI6LU9JQRRmWoxsNUXOleDDFEy6
# PcfW+E/IWia6+zJacprqcp+LeDBBSM3aSkg5H2RO1f0zvm6UMYZyip6R+uGkKffz
# I11DvLysdc1OM3hJ1mHqjRyJ5ueXAvnMZoeQkx6QMj5mb8xVo8gf6SYUR43ZJI6u
# FK79UT1h/+dXubf+mQaOicSXB/GqXxJQZtALsaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
