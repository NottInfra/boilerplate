class Yaml {
    hidden [object]$Document
    [string]$Path

    Yaml([string]$File) {
        if ([string]::IsNullOrWhiteSpace($File)) { throw '[!] config path required' }
        if (-not (Test-Path -LiteralPath $File)) { throw "[!] missing $File" }
        $this.Path = (Resolve-Path -LiteralPath $File).Path
        if ([IO.Path]::GetFileName($this.Path) -eq 'settings.cfg') { $this.CheckSignature() }
        $ErrorActionPreference = 'Stop'
        Import-Module powershell-yaml -ErrorAction Stop
        $this.Document = ConvertFrom-Yaml (Get-Content -LiteralPath $this.Path -Raw)
        if ($null -eq $this.Document) { throw "[!] failed to parse $($this.Path)" }
    }

    hidden [void] CheckSignature() {
        $tufPath = Join-Path (Split-Path -Parent $this.Path) 'release/lib/Tuf.ps1'
        if (-not (Test-Path -LiteralPath $tufPath)) { throw "[!] missing $tufPath" }
        if (-not ('Tuf' -as [type])) { . $tufPath }
        $tuf = New-Object -TypeName Tuf
        $tuf.TargetsKeyId = '4b7b9ec52e91431e7310abf27edf4d3b0abb39308801b038aad8dac35f0f8907'
        $tuf.TargetsPublicKeyHex = '5fb64cdf03bbce4a54d27cf1981614075066732297f1539a5d39160f6de7dc13'
        try {
            $tuf.CheckSigned($this.Path, ($this.Path + '.sig'), 'nottinfra.crt')
        }
        catch {
            throw ('[!] UNSIGNED_SETTINGS_CFG: ' + $_.Exception.Message)
        }
    }

    [object] Get([string]$Key) {
        $node = $this.Document
        if ([string]::IsNullOrWhiteSpace($Key)) { return $node }
        foreach ($part in $Key.Split('.')) {
            if ($null -eq $node) { return $null }
            if ($node -is [System.Collections.IDictionary]) {
                if (-not $node.Contains($part)) { return $null }
                $node = $node[$part]
                continue
            }
            $prop = $node.PSObject.Properties[$part]
            if ($null -eq $prop) { return $null }
            $node = $prop.Value
        }
        return $node
    }

    [string] Require([string]$Key) {
        $val = $this.Get($Key)
        if ($null -eq $val -or ($val -is [string] -and [string]::IsNullOrWhiteSpace($val))) {
            throw "[!] $Key not set in $($this.Path)"
        }
        if ($val -is [System.Collections.IDictionary] -or $val -is [System.Collections.IList]) {
            throw "[!] $Key is not a value in $($this.Path)"
        }
        return [string]$val
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCbycYmfsCXQpXf
# LNieGg6bQ5+Xb2NR8qUAUPl9nq5YaKCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIFmIoi3S
# AqrUPeyqJI0JJoiJOcDfeUuHdqDbKxLaCJhdMAsGCSqGSIb3DQEBAQSCAgAlR2S/
# nLwkYLAyPXoKrXo2jMitrUraGAzDdeQHTSybLPgaxuttSoMk2kMYFAeZkz0rQOq6
# OUZ+Q0Gfd6g3n+0DRnxu5mWI4CRvWAHGD+IZ78fWBYEN4HgBeaGn8v22ocWl6s2N
# 6LMceTZolUId6T8CHOkdSOxdYc46QHKUZIFFHCDrYzqkLo2BbiPuYE5ekoK3JQ1m
# YQYm3HdA8O1YRbnHlOaWiGssZ7KKWuy51ZUJ8JBtENYo8aU/QIuIHPE55ZCooX8g
# dr6hHIgOmzjrW8uEq+TNSSsePvXpv/J8AjKfxh2WSPy//xgMuWFoyRtHFng+Qcrl
# 1R4AMdYfKyjUXXdErlKiqvcMGwEArPMDMkUfesgWBxa01Ja8iIa6m163I+pDItJ+
# E2OQb+PHxyqHtUeOYw9iXOrBPKU2IwNVHU2uGzBxMf4StstzUPhzsh2/fihrcoPs
# kspgOI83bauJXu8uQXblqWtfwnPnfeAnXf7KzBRguMXNOSJr7FYB7Axi8XD/ki6v
# 7utb70x7kxBhCS++i8Bs6I4CqihbVnCAsH8KlBILk2DMf69FMT9nq5EJpfrcBtwk
# G7LmmnvmDau2iXv7zoCH12J9wb4KIcbLAXBhfOZtRd3HB9iqhCTLuspW1VuHcADR
# a3UdtTNnquZLi2t9TiBfJq0ostzhYl2DAKPtzKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
