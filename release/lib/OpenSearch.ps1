class OpenSearch {
    hidden [string]$Url
    hidden [string]$UserPass
    hidden [string]$Env
    hidden [string]$Stream
    hidden [string]$Staging
    hidden [string]$ProjectName
    hidden [Http]$Http

    OpenSearch([object]$Settings, [object]$Project, [string]$Env, [Http]$Http) {
        if ($Env -notin @('live', 'test')) { throw '[!] env required: live|test' }
        if (-not $Http) { throw '[!] OpenSearch requires Http' }
        if (-not $env:OPENSEARCH_USER) { throw '[!] OPENSEARCH_USER is required' }
        if (-not $env:OPENSEARCH_PASSWORD) { throw '[!] OPENSEARCH_PASSWORD is required' }
        $which = if ("$env:NETWORK" -eq 'cluster') { 'CLUSTER' } else { 'PUBLIC' }
        $this.Http = $Http
        $this.Url = ([string]$Settings.Require("ONPREM.ENDPOINTS.OPENSEARCH.$which")).TrimEnd('/')
        $name = $Project.Require('project')
        $this.Env = $Env
        $this.UserPass = "$($env:OPENSEARCH_USER):$($env:OPENSEARCH_PASSWORD)"
        $this.ProjectName = $name
        $this.Staging = $Env
        $this.Stream = ("$name-pipeline").ToLower()
    }

    [void] Step([string]$Step, [string]$Status) {
        $this.Step($Step, $Status, @{})
    }

    [void] Step([string]$Step, [string]$Status, [hashtable]$Extra) {
        if (-not $Extra) { $Extra = @{} }
        $fields = [ordered]@{
            event                    = 'pipeline_step'
            'deployment.environment' = $this.Env
            pipeline                 = @{
                staging = $this.Staging
                step    = $Step
                status  = $Status
            }
            project                  = $this.ProjectName
        }
        foreach ($k in $Extra.Keys) { $fields[$k] = $Extra[$k] }
        $this.WriteDoc($this.Stream, $fields)
    }

    [void] Finding([string]$Scanner, [string]$Status, [int]$Count, [string]$ReportFile) {
        $fields = [ordered]@{
            event                    = 'pipeline_finding'
            'deployment.environment' = $this.Env
            scanner                  = $Scanner
            status                   = $Status
            finding_count            = $Count
            report                   = $ReportFile
            project                  = $this.ProjectName
            pipeline                 = @{ staging = $this.Staging }
        }
        $this.WriteDoc(("$($this.ProjectName)-findings").ToLower(), $fields)
    }

    hidden [void] WriteDoc([string]$DataStream, [hashtable]$Fields) {
        $doc = [ordered]@{ '@timestamp' = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
        foreach ($k in $Fields.Keys) { $doc[$k] = $Fields[$k] }
        $headers = @{ 'Content-Type' = 'application/json' }
        $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($this.UserPass))
        $headers['Authorization'] = "Basic $b64"
        $body = ($doc | ConvertTo-Json -Depth 20 -Compress)
        $this.Http.Call(@{
                Method      = 'POST'
                Uri         = "$($this.Url)/$DataStream/_doc"
                Headers     = $headers
                Body        = $body
                ContentType = 'application/json'
                TimeoutSec  = 30
            }) | Out-Null
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDiSl8jak6wg6D2
# l/iUGcb/6edcGPciZ9a0a5GABZEB6aCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIBuLEhxr
# 6g2c/EIfb+IMfZo4CujzCOuUCBLpkcO4EYQWMAsGCSqGSIb3DQEBAQSCAgCNsTvv
# aOwDLx+x/8h4+sqL7zQz60wfKzMX+Q80oTWCE+cjrin9XOhbjKPiiJ/PN+qvISDz
# /bDM8Y/B1QI655Slzb7D+qokcgL84j5f8wiXz9xpIE/qGWt/Z0pxyC/ehhwjVj+9
# ceNFjFxhLGEA8YbfZgr8MmTdImHX4DXsSjOPSTBI8h3k4dJOZoPzKsGU3NHQTl4E
# OHtlQCVii5bpcUV5lbtp5TGLyN9QyCjKCLDhPDqlIjx+ZCLBuvlAbWIZYaVMeuwr
# ioXnYBOCs7sEgtvkyo4X7bt6sfkRO3llVPK5H8AC2Gj95iuBNndvSM2WdJ0/hHxP
# tS6IR5icmeoWEFiJHG7viI9ky94GIl9TX9O72FOo+PS1et31oc99Sle295G/sbcE
# fHjHFkSGppuek+F9lXAbKQGDIqIOh9IVtSxHR/Xg8tRbSUjD4zS7P0y6SzRQ3oi3
# ludkzKR14pm9vAttC7N9UsUhFW0hyZWJSzHplXd6dCuWeMZC0qTGkOnZv6PNo23X
# V3Z0xVjVwvT+yeFh3bfolzMY1JVE8VPfFjAyR8LzfHucDGaTXqBkZSNJz/8FI1zW
# a6GBq08myWLcQpVijHl56toEHS5eZlsSlaSLko2rlIEnQJA9itT/OR9KTzI3PxpF
# +UqxbjNiiOP7aAuYYbLpnkLg76ckIvEbaP5HtaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
