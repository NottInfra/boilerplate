class Keycloak {
    hidden [object]$Env
    hidden [object]$Settings
    [string]$Url
    [string]$Realm
    [string]$ClientId
    [string]$ClientSecret
    [string]$RedirectUri

    Keycloak([object]$Env) {
        $this.Init($Env, $null)
    }

    Keycloak([object]$Env, [object]$Settings) {
        $this.Init($Env, $Settings)
    }

    hidden [void] Init([object]$Env, [object]$Settings) {
        $this.Env = $Env
        $this.Settings = $Settings
        $raw = ($Env.Require('KEYCLOAK_URL')).TrimEnd('/')
        # settings.cfg binds KEYCLOAK_URL as .../realms/nottinfra
        if ($raw -match '^(?<base>.+)/realms/(?<realm>[^/]+)$') {
            $this.Url = $Matches['base']
            $this.Realm = $Matches['realm']
        }
        else {
            $this.Url = $raw
            $this.Realm = if ($Env.Get('KEYCLOAK_REALM')) { $Env.Get('KEYCLOAK_REALM') } else { 'nottinfra' }
        }
        $this.ClientId = if ($Env.Get('KEYCLOAK_CLIENT_ID')) { $Env.Get('KEYCLOAK_CLIENT_ID') } else { 'k6-provision' }
        $this.ClientSecret = $Env.Get('KEYCLOAK_CLIENT_SECRET')
        if ($Settings) {
            $this.RedirectUri = ([string]$Settings.Require('LOCAL.KEYCLOAK.OAUTH_REDIRECT_URL')).TrimEnd('/')
        }
    }

    [string] RealmBase() {
        return "$($this.Url)/realms/$($this.Realm)"
    }

    [string] PasswordToken([string]$Username, [string]$Password) {
        $endpoint = "$($this.RealmBase())/protocol/openid-connect/token"
        $body = @{
            grant_type = 'password'
            client_id  = $this.ClientId
            username   = $Username
            password   = $Password
        }
        if (-not [string]::IsNullOrWhiteSpace($this.ClientSecret)) {
            $body.client_secret = $this.ClientSecret
        }
        try {
            $r = Invoke-RestMethod -Method Post -Uri $endpoint -ContentType 'application/x-www-form-urlencoded' -Body $body
        }
        catch {
            throw "[!] Keycloak token request failed: $($_.Exception.Message)"
        }
        if (-not $r.access_token) { throw '[!] Keycloak returned an empty access token' }
        return [string]$r.access_token
    }

    # Opens the system browser for authorization-code (+ PKCE) login; waits on local callback.
    # Requires settings.cfg LOCAL.KEYCLOAK.OAUTH_REDIRECT_URL (pass Settings into the constructor).
    [string] BrowserToken() {
        if ([string]::IsNullOrWhiteSpace($this.RedirectUri)) {
            throw '[!] LOCAL.KEYCLOAK.OAUTH_REDIRECT_URL missing — construct Keycloak with settings.cfg'
        }
        $redirect = $this.RedirectUri
        # HttpListener wants a trailing slash on the prefix matching the path root.
        $uri = [uri]$redirect
        $listenPrefix = "$($uri.Scheme)://$($uri.Authority)/"
        if ($uri.AbsolutePath -and $uri.AbsolutePath -ne '/') {
            $listenPrefix = "$($uri.Scheme)://$($uri.Authority)$($uri.AbsolutePath.TrimEnd('/'))/"
        }

        $listener = [System.Net.HttpListener]::new()
        $listener.Prefixes.Add($listenPrefix)
        try {
            $listener.Start()
        }
        catch {
            throw "[!] cannot bind Keycloak callback $listenPrefix — $($_.Exception.Message)"
        }

        $state = [guid]::NewGuid().ToString('N')
        $verifierBytes = New-Object byte[] 32
        [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($verifierBytes)
        $verifier = [Convert]::ToBase64String($verifierBytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
        $sha = [Security.Cryptography.SHA256]::Create()
        $challengeHash = $null
        try {
            $challengeHash = $sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verifier))
        }
        finally { $sha.Dispose() }
        $challenge = [Convert]::ToBase64String($challengeHash).TrimEnd('=').Replace('+', '-').Replace('/', '_')

        $authUrl = "$($this.RealmBase())/protocol/openid-connect/auth?" + (@(
                "client_id=$([uri]::EscapeDataString($this.ClientId))"
                "redirect_uri=$([uri]::EscapeDataString($redirect))"
                'response_type=code'
                'scope=openid'
                "state=$state"
                'code_challenge_method=S256'
                "code_challenge=$challenge"
            ) -join '&')

        Write-Host "[+] Keycloak — opening browser (callback $redirect)"
        if (Get-Command open -ErrorAction SilentlyContinue) { & open $authUrl }
        elseif (Get-Command xdg-open -ErrorAction SilentlyContinue) { & xdg-open $authUrl }
        elseif ($IsWindows -or $env:OS -like '*Windows*') { Start-Process $authUrl }
        else { Write-Host "[!] Open: $authUrl" }

        $code = $null
        try {
            $ctx = $listener.GetContext()
            $req = $ctx.Request
            $res = $ctx.Response
            $qsState = [string]$req.QueryString['state']
            $qsCode = [string]$req.QueryString['code']
            $qsErr = [string]$req.QueryString['error']
            $html = '<html><body><h2>Keycloak auth complete — return to the terminal.</h2></body></html>'
            $bytes = [Text.Encoding]::UTF8.GetBytes($html)
            $res.ContentType = 'text/html; charset=utf-8'
            $res.ContentLength64 = $bytes.Length
            $res.OutputStream.Write($bytes, 0, $bytes.Length)
            $res.OutputStream.Close()
            if ($qsErr) { throw "[!] Keycloak OAuth error: $qsErr" }
            if ($qsState -ne $state) { throw '[!] Keycloak OAuth state mismatch' }
            if (-not $qsCode) { throw '[!] Keycloak OAuth missing code' }
            $code = $qsCode
        }
        finally {
            $listener.Stop()
            $listener.Close()
        }

        $tokenBody = @{
            grant_type    = 'authorization_code'
            client_id     = $this.ClientId
            code          = $code
            redirect_uri  = $redirect
            code_verifier = $verifier
        }
        if (-not [string]::IsNullOrWhiteSpace($this.ClientSecret)) {
            $tokenBody.client_secret = $this.ClientSecret
        }
        try {
            $token = Invoke-RestMethod -Method Post -Uri "$($this.RealmBase())/protocol/openid-connect/token" `
                -ContentType 'application/x-www-form-urlencoded' -Body $tokenBody
        }
        catch {
            throw "[!] Keycloak token exchange failed: $($_.Exception.Message)"
        }
        if (-not $token.access_token) { throw '[!] Keycloak returned an empty access token' }
        Write-Host '[+] Keycloak browser login OK'
        return [string]$token.access_token
    }

    [bool] TokenHasRole([string]$AccessToken, [string]$Role) {
        $parts = $AccessToken.Split('.')
        if ($parts.Count -lt 2) { return $false }
        $payload = $parts[1].Replace('-', '+').Replace('_', '/')
        switch ($payload.Length % 4) {
            2 { $payload += '==' }
            3 { $payload += '=' }
        }
        try {
            $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload))
            $claims = $json | ConvertFrom-Json
        }
        catch {
            return $false
        }
        $roles = @()
        if ($claims.realm_access -and $claims.realm_access.roles) {
            $roles += @($claims.realm_access.roles)
        }
        if ($claims.resource_access) {
            foreach ($prop in $claims.resource_access.PSObject.Properties) {
                if ($prop.Value.roles) { $roles += @($prop.Value.roles) }
            }
        }
        return $roles -contains $Role
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCkojuFF8jYyxM9
# NxxEhCE03vT9b9YV3WDIBW4m7VWCdKCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIAZ4MCR+
# rsmH7wDhzyLcmKKPfTmDYOA2+DfgXAqixVJCMAsGCSqGSIb3DQEBAQSCAgAaMjX1
# wZMO0cgag1AjGvu+kTA5CqiFdoZ5rqtMKL16AtuNifxwDyFlsRG/XZdGfziGbA4a
# c4lhV7us5T1ChU0vC0wJPtR5kavzkScxJ25R29gz/kwxdcHNs6o53nqdFyKkHoaA
# hW82rJNUfZj94vIGEac3B5rqmVeBNcxEnxw3GSN2yAGaXt9KliGCdT92XGhXYaEo
# IZZ3LfPx6B8+0kQVtup4/3vChXxCXWcvHvCCXW7KuqKzQT1n77mc/gorQj/NQzSX
# E2nKNBsYeu1F2Q4OA8Msj/o4W1QAKvl5hZ8oOZvGpwXGExDSanXDzuysPW5Bhv7x
# 3eQXsHjo460BAMjWwk7gRASFc5bZr72ZAPaLupeDHVm+ThHs9K4GW4wvIThwf0z/
# JohFAlBuToFF253ZHAUsg6tCcYxfOvAkYipjNESNr5zRcQO9OhQ+NZnzvU8yvpcq
# 20Sd5CgzF7mIPadcWj84HI7qXvFMHMton1k2fCZTMxux2I4vR18tLIqG3M4YDzjK
# VY71H9SIc7Kl3XmhnsZyzLUTxo6V5bmGMB/S6PyOnckZtg/XNjaicXa0LoqEaQuY
# PMahlOTGOBo7HaZVQ66h74ggRzpwaulyXgs6ajcZtjzcB/0hI7d2xOz9Z5x4bvkV
# 42NjsBYYs7oyBjUTJKRoMmFvGhV16Ldod62OIaErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
