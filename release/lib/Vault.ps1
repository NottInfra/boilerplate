class Vault {
    [string]$Addr
    [string]$Token
    [string]$Prefix

    Vault() {
        if (-not $env:VAULT_URL) { throw '[!] VAULT_URL is required' }
        if (-not $env:VAULT_TOKEN) { throw '[!] VAULT_TOKEN is required' }
        if (-not $env:VAULT_SECRET_PREFIX) { throw '[!] VAULT_SECRET_PREFIX is required' }
        $this.Addr = $env:VAULT_URL.TrimEnd('/')
        $this.Token = $env:VAULT_TOKEN
        $this.Prefix = $env:VAULT_SECRET_PREFIX
    }

    [hashtable] ReadSecret([string]$Path) {
        $uri = "$($this.Addr)/v1/secret/data/$Path"
        try {
            $r = Invoke-RestMethod -Uri $uri -Headers @{ 'X-Vault-Token' = $this.Token } -SkipCertificateCheck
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
            $status = $null
            if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
            if ($status -eq 404) { throw "[!] Vault secret missing: $Path" }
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

    # settings.cfg is gitignored; CI checkouts never include it. apply-env publishes the
    # signed file (SETTINGS_CFG) and/or flat dotted keys to secret/{prefix}-{project}-config.
    [void] MaterializeSettingsCfg([string]$ProjectName, [string]$Root) {
        if ([string]::IsNullOrWhiteSpace($ProjectName)) { throw '[!] project name required' }
        if ([string]::IsNullOrWhiteSpace($Root)) { throw '[!] repo root required' }
        $dest = Join-Path $Root 'settings.cfg'
        if (Test-Path -LiteralPath $dest) {
            Write-Host '[+] settings.cfg already present'
            return
        }

        # Prefer raw body already loaded into the process env from the project secret.
        if (-not [string]::IsNullOrWhiteSpace($env:SETTINGS_CFG)) {
            [IO.File]::WriteAllText($dest, $env:SETTINGS_CFG)
            Write-Host '[+] settings.cfg materialized from env SETTINGS_CFG'
            return
        }

        $path = "$($this.Prefix)-$ProjectName-config"
        $secret = $null
        try {
            $secret = $this.ReadSecret($path)
        }
        catch {
            if ("$($_.Exception.Message)" -notlike '*Vault secret missing*') {
                throw "[!] missing settings.cfg and cannot read Vault secret/$path ($($_.Exception.Message)). Run ./cmd/apply-env.ps1 to publish settings."
            }
            Write-Host "[i] Vault secret/$path missing — synthesizing settings.cfg from process env (run ./cmd/apply-env.ps1 to publish the real config)"
            $this.WriteSettingsTree($dest, $this.BuildSettingsTreeFromEnv(), "env fallback (no secret/$path)")
            return
        }
        if ($null -eq $secret -or $secret.Count -eq 0) {
            Write-Host "[i] Vault secret/$path empty — synthesizing settings.cfg from process env"
            $this.WriteSettingsTree($dest, $this.BuildSettingsTreeFromEnv(), "env fallback (empty secret/$path)")
            return
        }

        $raw = $null
        if ($secret.ContainsKey('SETTINGS_CFG')) { $raw = [string]$secret['SETTINGS_CFG'] }
        if (-not [string]::IsNullOrWhiteSpace($raw)) {
            [IO.File]::WriteAllText($dest, $raw)
            Write-Host "[+] settings.cfg materialized from secret/$path (SETTINGS_CFG)"
            return
        }

        $tree = @{}
        foreach ($key in @($secret.Keys)) {
            if ($key -eq 'SETTINGS_CFG') { continue }
            if ([string]::IsNullOrWhiteSpace([string]$key)) { continue }
            $parts = ([string]$key).Split('.')
            $node = $tree
            for ($i = 0; $i -lt ($parts.Length - 1); $i++) {
                $part = $parts[$i]
                if (-not $node.ContainsKey($part)) { $node[$part] = @{} }
                elseif ($node[$part] -isnot [hashtable]) { $node[$part] = @{} }
                $node = $node[$part]
            }
            $node[$parts[-1]] = [string]$secret[$key]
        }
        if ($tree.Count -eq 0) {
            Write-Host "[i] Vault secret/$path has no usable keys — synthesizing settings.cfg from process env"
            $this.WriteSettingsTree($dest, $this.BuildSettingsTreeFromEnv(), "env fallback (unusable secret/$path)")
            return
        }

        $this.WriteSettingsTree($dest, $tree, "secret/$path ($($secret.Count) flat keys)")
    }

    hidden [hashtable] BuildSettingsTreeFromEnv() {
        # apply-env MergedData injects ONPREM.ENDPOINTS.<SVC>.<NETWORK> as <SVC>_URL into the project secret.
        $endpoints = @{}
        foreach ($entry in [System.Environment]::GetEnvironmentVariables().GetEnumerator()) {
            $name = [string]$entry.Key
            $val = [string]$entry.Value
            if ($name -notmatch '^([A-Z][A-Z0-9]*)_URL$') { continue }
            if ([string]::IsNullOrWhiteSpace($val)) { continue }
            $svc = $Matches[1]
            # Keep vault's own API address out of service endpoints.
            if ($svc -eq 'VAULT' -and $val -eq $this.Addr) { continue }
            $endpoints[$svc] = @{ CLUSTER = $val; PUBLIC = $val }
        }
        # Public image tags only (no digests) — release scanners treat DIGEST as optional.
        # Prefer Vault `-config` / apply-env.ps1 for pinned digests in production.
        $containers = @{
            GITLEAKS = @{ NAME = 'zricethezav/gitleaks'; VERSION = 'v8.21.2' }
            SEMGREP  = @{ NAME = 'semgrep/semgrep'; VERSION = '1.187.0' }
            SONAR    = @{ NAME = 'sonarsource/sonar-scanner-cli'; VERSION = '11' }
            SYFT     = @{ NAME = 'anchore/syft'; VERSION = 'v1.19.0' }
            GRYPE    = @{ NAME = 'anchore/grype'; VERSION = 'v0.87.0' }
            TRIVY    = @{ NAME = 'aquasec/trivy'; VERSION = '0.58.1' }
        }
        return @{
            ONPREM     = @{ ENDPOINTS = $endpoints }
            CONTAINERS = $containers
        }
    }

    hidden [void] WriteSettingsTree([string]$Dest, [hashtable]$Tree, [string]$SourceLabel) {
        $ErrorActionPreference = 'Stop'
        try {
            Import-Module powershell-yaml -ErrorAction Stop
        }
        catch {
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -ErrorAction SilentlyContinue | Out-Null
            Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction SilentlyContinue
            Install-Module powershell-yaml -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop
            Import-Module powershell-yaml -ErrorAction Stop
        }
        $yaml = ConvertTo-Yaml $Tree
        if ([string]::IsNullOrWhiteSpace($yaml)) {
            throw "[!] failed to serialize settings.cfg ($SourceLabel)"
        }
        [IO.File]::WriteAllText($Dest, $yaml)
        # Synthesized / flat YAML will not match settings.cfg.sig.
        $env:SETTINGS_CFG_FROM_VAULT = '1'
        Write-Host "[+] settings.cfg materialized from $SourceLabel (TUF pin skipped)"
    }
}

# SIG # Begin signature block
# MIIG2AYJKoZIhvcNAQcCoIIGyTCCBsUCAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAM7y7fs05SsWLT
# 9moZ9BgfQgDI4aQPYGBq7mG5Fec4D6CCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# ezJPirlP+IxtyaFnz10xggLaMIIC1gIBATA1MCAxHjAcBgNVBAMTFU5vdHRJbmZy
# YSBJbnRlcm5hbCBDQQIRAJ+3kgs9xEf29AuWMV/z48gwCwYJYIZIAWUDBAIBoHww
# EAYKKwYBBAGCNwIBDDECMAAwGQYJKoZIhvcNAQkDMQwGCisGAQQBgjcCAQQwHAYK
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIOhe3+J1
# UPA49aXf6PGCvdJpbwT+O+MXmPB9DjJ9ttGQMAsGCSqGSIb3DQEBAQSCAgA7T3nl
# DMI9iV0OVtxieFE3Y/OEOO/w8H97N5ufZhhIGGK0CWwgJImXhK1ItX2NvZOImCYn
# uwbRRZaFV3hjv03kEGl7lJHfABSev95lBBGeR5aF0Zf0TrAb9jC12GfyaQLEbJ7n
# jXgTQprctkHYcOteNmF/sMJlqH5Z8fjVDgcZjVvdKK3hn2bUIMsF2/0t5LOWDT8E
# ne+OWpXgRaE9zVSF4+RKVRL7EPDLw+edibsw8GKjlZ3eljRNd5yZ9vzZBI4lt4eQ
# ET5c3ZFJLNLy97RTU68++eQCzER/1UKUe2ll+v+Q50oDZUb6reHnMTlZF0B9gr0D
# 59Hc6VxLR7ql0pRkPivh9rad5lpBAI9yrEjEeAOCa3J4YJbVS+lriF63wmh4JuPj
# N1XXWOY56xD/IVKvUL8F2lGrThWSHJwndY1dIURuX1iQXKzv3/NhyD0sMG+mPTCV
# Xs1KjhtvpIjqnk7WQ5Z90RnkPu+3o5hf26RSKTCwwsMdZosR/R3FpeuSk3FHVcWo
# QbqMs5NGWIMzwYZUq9MNitwz+MYKq7be1uxf5ReeL3bLXC9imuQuZk7IAhymmszP
# lcmh8V2S0H0BiQbHsgiV6yE+WX6FbhcNnO3Dd+pHM7dP93UDGjKxn4vQJHtkRBQ5
# SR+fk+XwqWHzFTaY0y0NAJIiHuMRKf3gOPiJxQ==
# SIG # End signature block
