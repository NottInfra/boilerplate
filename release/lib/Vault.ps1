class Vault {
    [string]$Addr
    [string]$Token
    [string]$Prefix
    hidden [Http]$Http

    Vault([Http]$Http) {
        if (-not $Http) { throw '[!] Vault requires Http' }
        if (-not $env:VAULT_URL) { throw '[!] VAULT_URL is required' }
        if (-not $env:VAULT_TOKEN) { throw '[!] VAULT_TOKEN is required' }
        if (-not $env:VAULT_SECRET_PREFIX) { throw '[!] VAULT_SECRET_PREFIX is required' }
        $this.Http = $Http
        $this.Addr = $env:VAULT_URL.TrimEnd('/')
        $this.Token = $env:VAULT_TOKEN
        $this.Prefix = $env:VAULT_SECRET_PREFIX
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
            if ("$($_.Exception.Message)" -match 'HTTP 404') { throw "[!] Vault secret missing: $Path" }
            throw "[!] Vault read failed: $uri ($($_.Exception.Message))"
        }
    }

    [void] LoadEnv([string]$ProjectName) {
        $path = "$($this.Prefix)-$ProjectName"
        $secret = $this.ReadSecret($path)
        foreach ($key in $secret.Keys) {
            Set-Item -Path "env:$key" -Value $secret[$key]
        }
        $env:VAULT_SECRET_PATH = $path
        Write-Host "[+] Vault secret/$path loaded ($($secret.Count) keys)"
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBpCzDBrHbaxAlf
# CAEiag00XUPrtzzQW31ssV20nRqu2KCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIDDlfdJ3
# Ir7PuFdecBVZyuhH5o1rx7uWwQdf8wR6SV66MAsGCSqGSIb3DQEBAQSCAgBaH4X7
# h1YSgcYeo9hUUufuw00XkT79c2xVAO4pbrnLCikvuS4OE4s4vLTzC5CTaG72In5n
# RomTBNgWtxzP0Vc3NBD4gKsQmFSwnenNMtc+exh17JTBF65NAdg9yltCAPnYMYbH
# 3y1Zq9QCDuZfhZsA431DFuJvXBTnfC7m9zQqrCrjvJFrqaIhDifncrbPv8Lq6//9
# +U0lg0nOD7rzGHZkIiBRsH1jAHLcwziQL6m2Gm1KgbQhe2e+IdsMQtLcCS7v9J8s
# oCFO36+Di+nDWOMP+P41zIPOZYxdJ+n6873DZDoc3l9ZvxC64oq3BAgs2eph4wJC
# o2fxM5Y5rfCKX5/kvuGmUzq96Co4IWJSKqv4ZwOmrEFngG+DMFPRHP7imC3Bmmt9
# zaC7EzuYZpF7l5hcUVmygQLIdbynZNB5Li8lHrUGPRvvLMaMXbpnJnCGIt0ev2WZ
# 2HuXVgZrrRanx9os2wTbXYSQ9PILCw5l+s51jD3urEDnsoug877Fdv/47bNARlg1
# 3/k4Ibucu1hpQGGWPvGWdzwC53rzCOl8D0/xCGCfVFNn80Pradzmczy7RuADA+nS
# FOTZwP0ET7lHjb5qY0o6btoixCDJ33R1G/cpIbhlmck7whOuc0F2mmlnjU/+fOkc
# m5mi6WHKITiTN+guZUZchbzeZEjGwzQrZq864KErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
