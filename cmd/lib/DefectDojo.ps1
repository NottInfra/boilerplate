class DefectDojo {
    [string]$Url
    [string]$Token
    [int]$EngagementId
    [Yaml]$Project
    [Env]$Env
    hidden [Http]$Http

    DefectDojo([Yaml]$Project, [Env]$Env, [Http]$Http) {
        if (-not $Project) { throw '[!] DefectDojo requires project.cfg' }
        if (-not $Env) { throw '[!] DefectDojo requires Env' }
        if (-not $Http) { throw '[!] DefectDojo requires Http' }
        $this.Project = $Project
        $this.Env = $Env
        $this.Http = $Http
        $this.Url = $this.Env.Require('DEFECTDOJO_URL').TrimEnd('/')
        $this.Token = $this.Env.Require('DEFECT_DOJO_API_TOKEN')
        $engId = $this.Env.Get('DEFECT_DOJO_ENGAGEMENT_ID')
        if ($engId) { $this.EngagementId = [int]$engId }
    }

    [int] EnsureEngagement() {
        if ($this.EngagementId) { return $this.EngagementId }
        $staging = if ($this.Env.Name -eq 'live') { 'live' } else { 'test' }
        $engagementName = "$($this.Project.Require('project'))-$staging"
        $productId = $this.EnsureProduct()
        $existing = $this.FindEngagement($productId, $engagementName)
        if ($existing) {
            $this.EngagementId = [int]$existing.id
            Write-Host "[+] Defect Dojo engagement: $engagementName (id=$($this.EngagementId))"
            return $this.EngagementId
        }
        $created = $this.CreateEngagement($productId, $engagementName)
        $this.EngagementId = [int]$created.id
        Write-Host "[+] Defect Dojo engagement created: $engagementName (id=$($this.EngagementId))"
        return $this.EngagementId
    }

    [void] ImportScan([string]$Staging, [string]$ScanType, [string]$ReportFile, [string]$StepName) {
        if (-not $this.EngagementId) { throw '[!] DEFECT_DOJO_ENGAGEMENT_ID is required' }
        if (-not (Test-Path $ReportFile)) { throw "[!] report missing: $ReportFile" }
        $title = "$($this.Project.Require('project'))-$Staging-$StepName"
        $form = @{
            scan_type        = $ScanType
            test_title       = $title
            engagement       = $this.EngagementId
            file             = Get-Item -LiteralPath $ReportFile
            active           = 'true'
            verified         = 'true'
            minimum_severity = 'Info'
        }
        Write-Host "[+] Defect Dojo import: $ScanType → $title"
        $r = $this.Http.Call(@{
                Method  = 'POST'
                Uri     = "$($this.Url)/api/v2/reimport-scan/"
                Headers = @{
                    Authorization = "Token $($this.Token)"
                    Accept        = 'application/json'
                }
                Form    = $form
            })
        if ($r.statistics) {
            Write-Host "[+] Defect Dojo: created=$($r.statistics.created) reactivated=$($r.statistics.reactivated)"
        }
    }

    hidden [int] ProductTypeId() {
        $headers = @{
            Authorization = "Token $($this.Token)"
            Accept        = 'application/json'
        }
        $r = $this.Http.Call(@{
                Uri     = "$($this.Url)/api/v2/product_types/?limit=1"
                Headers = $headers
            })
        if (-not $r.results -or @($r.results).Count -eq 0) { throw '[!] Defect Dojo product type is required' }
        return [int]$r.results[0].id
    }

    hidden [int] EnsureProduct() {
        $headers = @{
            Authorization = "Token $($this.Token)"
            Accept        = 'application/json'
        }
        $name = $this.Project.Require('project')
        $uri = "$($this.Url)/api/v2/products/?name=$([uri]::EscapeDataString($name))"
        $r = $this.Http.Call(@{
                Uri     = $uri
                Headers = $headers
            })
        foreach ($p in $r.results) {
            if ($p.name -eq $name) {
                Write-Host "[+] Defect Dojo product: $name (id=$($p.id))"
                return [int]$p.id
            }
        }
        $body = (@{ name = $name; description = $name; prod_type = $this.ProductTypeId() } | ConvertTo-Json -Compress)
        $created = $this.Http.Call(@{
                Method      = 'POST'
                Uri         = "$($this.Url)/api/v2/products/"
                Headers     = ($headers + @{ 'Content-Type' = 'application/json' })
                Body        = $body
                ContentType = 'application/json'
            })
        Write-Host "[+] Defect Dojo product created: $name (id=$($created.id))"
        return [int]$created.id
    }

    hidden [object] FindEngagement([int]$ProductId, [string]$Name) {
        $headers = @{
            Authorization = "Token $($this.Token)"
            Accept        = 'application/json'
        }
        $uri = "$($this.Url)/api/v2/engagements/?product=$ProductId&name=$([uri]::EscapeDataString($Name))"
        $r = $this.Http.Call(@{
                Uri     = $uri
                Headers = $headers
            })
        foreach ($e in $r.results) {
            if ($e.name -eq $Name) { return $e }
        }
        return $null
    }

    hidden [object] CreateEngagement([int]$ProductId, [string]$Name) {
        $headers = @{
            Authorization  = "Token $($this.Token)"
            Accept         = 'application/json'
            'Content-Type' = 'application/json'
        }
        $start = (Get-Date).ToString('yyyy-MM-dd')
        $end = (Get-Date).AddYears(1).ToString('yyyy-MM-dd')
        $body = (@{
                product      = $ProductId
                name         = $Name
                target_start = $start
                target_end   = $end
                status       = 'In Progress'
            } | ConvertTo-Json -Compress)
        return $this.Http.Call(@{
                Method      = 'POST'
                Uri         = "$($this.Url)/api/v2/engagements/"
                Headers     = $headers
                Body        = $body
                ContentType = 'application/json'
            })
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAWuuVdCqUQcKzt
# XqJLiEPPmgIX+cM7lszCHb3Dqk9fbaCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIMb7Glkj
# gNmjGsqN7W7CYaIipuvLgzi6DRq1XKM73j7cMAsGCSqGSIb3DQEBAQSCAgCfZEhe
# cSR5IjzweMrucPV5ktDs4HfdZNX5NrW7gCVwzKHv/rFPC0o+x02EdwHCCQnh9VUx
# U+XG5O7o/k6KG3vEXXVtNuobTiaOEEGmffJFRq1M62Lo5hy8vgZV104OEZrCMU+D
# ovEGO3ENZEoP1evoI+EPt/g6Eo4wgA/jywO+Pq4avIBQSASeKBOwKghTfdbirE//
# NA4EwPdXtbHL9Y6D2vY6x+sPcu+RrWqjFbZoW1HdFbbjTVx12nydX+RHecbltI50
# YwM1eIdy1JlZhQ6mQJPysGa5Y/ukuG5O+diF+Yxf6qr6XfQbGntymM1S6y/p/lnR
# nBEWuwGo4kDcESPIqmXbh+/Difd9Gi3aVBfPgqJgaNp7PyV2KXWsXdit0TUS08fc
# IVevoJjOUceQdYS2xapFUA5avTPrvmgkCuvlaTKhTZYfQHfHmdHL/Bvx0HquHE34
# FidRP3zrvGgHgrZL/OCHHikFG1YSYWPMTTmYqFCjkSHcxT3urL/M1KTebgktFTLX
# uGJ4eXYRj+wiY9l3UPfbIeqlrtAG0adk71Kq2LL3EuOz23o7szWQULGuK0RmVPjG
# Is7RpdqRqYeOfJ+M6oBpreYJL62nYtFQulkFaLcW2cFsvJ6XYE6x0uv+q/J/yvfu
# El42FwvThbstYo/dvm6iWlezMGBNTWv8AFt+7qErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
