# NottInfra Internal CA (TUF target nottinfra.crt). Construct in orchestrators; inject into Http.

class Ca {
    # Same pin as Yaml / settings.cfg verification — public trust material, not a secret.
    hidden [string]$TargetsKeyId = '4b7b9ec52e91431e7310abf27edf4d3b0abb39308801b038aad8dac35f0f8907'
    hidden [string]$TargetsPublicKeyHex = '5fb64cdf03bbce4a54d27cf1981614075066732297f1539a5d39160f6de7dc13'
    hidden [string]$Target = 'nottinfra.crt'

    hidden [Tuf]$Tuf
    hidden [string]$PemText
    hidden [string]$FilePath

    Ca([Tuf]$Tuf) {
        if (-not $Tuf) { throw '[!] Ca requires Tuf' }
        if ([string]::IsNullOrWhiteSpace($Tuf.TargetsKeyId)) {
            $Tuf.TargetsKeyId = $this.TargetsKeyId
        }
        if ([string]::IsNullOrWhiteSpace($Tuf.TargetsPublicKeyHex)) {
            $Tuf.TargetsPublicKeyHex = $this.TargetsPublicKeyHex
        }
        $this.Tuf = $Tuf
    }

    [string] Pem() {
        if (-not [string]::IsNullOrWhiteSpace($this.PemText)) { return $this.PemText }
        $pem = $this.Tuf.GetTargetText($this.Target)
        if ([string]::IsNullOrWhiteSpace($pem) -or $pem -notmatch 'BEGIN CERTIFICATE') {
            throw "[!] TUF CA $($this.Target) is not a PEM certificate"
        }
        $this.PemText = $pem.Trim() + "`n"
        return $this.PemText
    }

    # On-disk PEM for tools that take --cacert (curl, openssl).
    [string] Path() {
        if (-not [string]::IsNullOrWhiteSpace($this.FilePath) -and (Test-Path -LiteralPath $this.FilePath)) {
            return $this.FilePath
        }
        $dir = Join-Path ([IO.Path]::GetTempPath()) 'nottinfra-ca'
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir | Out-Null
        }
        $path = Join-Path $dir 'nottinfra.crt'
        [IO.File]::WriteAllText($path, $this.Pem())
        $this.FilePath = $path
        return $this.FilePath
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBRlRgUw3DZt40/
# snDWUGyMmbDg567lx4P4isSWI7u6T6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEICesDzZh
# fkTjl0qpNJzdn0yaWGfawsRCe9IDZJsz+WGjMAsGCSqGSIb3DQEBAQSCAgA8escz
# vrtGfn75pmlCso2zXQWgW8ghe4hcwg5NcnEKH/2rF2iAgwUvXE18WPsUqsCq6BtW
# 5kOX1NWB5QEUoQBUVfRyp9ecKPNy6ljzdbmuZWhWh0k1cuxkDro5SDSgLpV/fzUj
# k5cSoxaprDwycSb5KxdmknYKEMzrBiKcYjrs7N4uHOB8SNAxFhmG7uGtAj3VYQOH
# 5vf35wA3llmDeYWzt17iMPN4dAKZAMC4KR20AF7O8NF7GjpGSveLBz9kFNeqraeb
# sv44cgyH5iWl7mZSQNeN47V+UDIZpy1gKHRKIFr/PWajwqldIjBwkJFSa3a38yms
# Yfp8FPb6D5bo7XjltcTtdYzQbXhB45Vu67C4y83HLmQa4tn0rL/JN/d0+MoIh7Hi
# UKl95lf58sJ+K4+DBe3MwKK+ppZS7gLXjbonuU9rQ7AAYVjDGzXFLm0MVEFkUnbC
# skNblylbgGuOdOnb8a3+lPVMpvn1/d6FBNWnqIRJNRU4cd3uDGQVArahJWyxcUTL
# vKfVEGqBdFKSIFn1ICOjdRsHAuV/v/cg2zaLkXLFaDzi7zw6eNO+aSlFPOmtiPfZ
# uG7LswwrUYu5UD8TA2NWn12x3mFYG1OI8xmu+9QURxSqQ2Sq3orNS5BuaTpJSVKb
# BYVzuYCdektzyb4JjJxIaaSP9XDSkqoAojXwYKErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
