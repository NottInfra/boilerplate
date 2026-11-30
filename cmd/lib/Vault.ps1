class Vault {
    [string]$Addr
    [string]$Token
    [Env]$Env
    hidden [Http]$Http

    Vault([Env]$Env, [Http]$Http) {
        if (-not $Env) { throw '[!] Vault requires Env' }
        if (-not $Http) { throw '[!] Vault requires Http' }
        $this.Env = $Env
        $this.Http = $Http
        $this.Addr = $this.Env.Require('VAULT_URL').TrimEnd('/')
        $this.Token = $this.Env.Require('VAULT_TOKEN')
    }

    [string] Staging() {
        switch ($this.Env.Name.ToLower()) {
            'live' { return 'live' }
            'test' { return 'test' }
        }
        throw "[!] apply-env only pushes test/live env files (selected ENV=$($this.Env.Name))"
    }

    [hashtable] ReadSecret([string]$Path) {
        $uri = "$($this.Addr)/v1/secret/data/$Path"
        try {
            $r = $this.Http.Call(@{
                    Uri     = $uri
                    Headers = @{ 'X-Vault-Token' = $this.Token }
                })
            $data = $r.data.data
            if ($null -eq $data) { return @{} }
            if ($data -is [hashtable]) { return $data }
            $h = @{}
            foreach ($p in $data.PSObject.Properties) {
                $h[$p.Name] = $p.Value
            }
            return $h
        }
        catch {
            if ("$($_.Exception.Message)" -match 'HTTP 404') { return @{} }
            throw "[!] Vault read failed: $uri ($($_.Exception.Message))"
        }
    }

    [void] Load([string]$Path) {
        $secret = $this.ReadSecret($Path)
        foreach ($k in $secret.Keys) {
            Set-Item -Path "env:$k" -Value $secret[$k]
        }
        $env:VAULT_SECRET_PATH = $Path
    }

    [void] Health() {
        $uri = "$($this.Addr)/v1/sys/health?standbyok=true&sealedcode=503&uninitcode=503"
        try {
            $this.Http.Call(@{ Uri = $uri }) | Out-Null
        }
        catch {
            throw "[!] Vault health check failed: $uri ($($_.Exception.Message))"
        }
    }

    [hashtable] Compare([string]$Path, [hashtable]$Data) {
        $existing = $this.ReadSecret($Path)
        $added = 0
        $changed = 0
        $unchanged = 0
        foreach ($key in $Data.Keys) {
            if (-not $existing.ContainsKey($key)) { $added++ }
            elseif ([string]$existing[$key] -ne [string]$Data[$key]) { $changed++ }
            else { $unchanged++ }
        }
        $removed = 0
        foreach ($key in $existing.Keys) {
            if (-not $Data.ContainsKey($key)) { $removed++ }
        }
        return @{ Added = $added; Changed = $changed; Unchanged = $unchanged; Removed = $removed }
    }

    [void] WriteSecret([string]$Path, [hashtable]$Data) {
        $uri = "$($this.Addr)/v1/secret/data/$Path"
        $body = (@{ data = $Data } | ConvertTo-Json -Depth 20 -Compress)
        $this.Http.Call(@{
                Method      = 'POST'
                Uri         = $uri
                Headers     = @{ 'X-Vault-Token' = $this.Token }
                Body        = $body
                ContentType = 'application/json'
            }) | Out-Null
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDUv8LCYNFvHcK7
# 0dqMzCkjm4Wv1O0ri7IpyMlXwSXk0qCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIPUhn57+
# ElOOEiGrY2oyZxnSqOBl4iY0TOQEGdcaCQIcMAsGCSqGSIb3DQEBAQSCAgCGEkrD
# m79PdGj4v/tlfp2GtnHN07lfPBktUMIAsKD9e9chqQ86lKycbsEbUOWzB2j5BNJE
# X5JEDYkH5lEdscO3/tBLqRolclU9F9nuTV9NGiQQYtQ62wB/tdtZ7PIkhZAHepUP
# 8TPXQ7km07upeXzHt4UCak0LdMSd57FxnnYh4cVcbAAO1H07USivRli741WlAUys
# 2zLnwV1EGDBcOMEtsP5QUZ8oEXvRBlGVCLcol90DSJaanURF7Wwx2AXRwqyT/sPK
# Df0mpR3acHpwm+qloYxIwZ9E90W191sfsdt+HLHCvIEYAVmRO13IHq7fufbjYkn5
# K+jDZ3k+AmUGRg55GOzHB4iklzpzT99lTtctGq66rad1YJB6IRp59J25+qZjiDpQ
# 0gZ3YI7VTKNzpOgyh1YFRaJCxXexuRKqcSQvHRJUI7pnP9ml/oRL0mfM0WQaN4p9
# 26rOnMWJ2oVQk15u7usDQWM2b2bNE8BvMhUsv3T9x7SpFxT6wCCH/13VDQxAE5mQ
# Xj6WTTheQF6QuN69k6U7O1BOKl+Yq/l3TV8+bF0tWqC4LX6/3jTdqAiB4NlLh6gl
# GFI9YA8i24zisAMXbZ3lCG4Pg674nF4041NnINjNKFq41LHQbAvgAx5BpgQO7wFT
# AO/u+mQTg6HDh5D7b2LFxj24lwKFL/iatNCaVKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
