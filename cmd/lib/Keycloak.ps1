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
