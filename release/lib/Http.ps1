# HTTPS to on-prem services: trust NottInfra Internal CA via curl --cacert.
# Construct in orchestrators with an injected Ca. No -SkipCertificateCheck.

class Http {
    hidden [Ca]$Ca

    Http([Ca]$Ca) {
        if (-not $Ca) { throw '[!] Http requires Ca' }
        $this.Ca = $Ca
    }

    hidden [string] Curl() {
        foreach ($name in @('curl', 'curl.exe')) {
            $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue |
                Select-Object -First 1
            if ($cmd -and $cmd.Source) { return [string]$cmd.Source }
        }
        throw '[!] curl not found (required for Http.Call)'
    }

    # Drop-in for Invoke-RestMethod against internal endpoints.
    # Supported keys: Method, Uri, Headers, Body, ContentType, TimeoutSec, Form, InFile, OutFile
    [object] Call([hashtable]$Params) {
        if (-not $Params -or -not $Params.ContainsKey('Uri') -or [string]::IsNullOrWhiteSpace([string]$Params.Uri)) {
            throw '[!] Http.Call requires Uri'
        }

        $uri = [string]$Params.Uri
        $method = if ($Params.ContainsKey('Method') -and $Params.Method) {
            ([string]$Params.Method).ToUpperInvariant()
        }
        else {
            'GET'
        }
        $timeoutSec = 60
        if ($Params.ContainsKey('TimeoutSec') -and $Params.TimeoutSec) {
            $timeoutSec = [int]$Params.TimeoutSec
        }

        $curlArgs = [System.Collections.Generic.List[string]]::new()
        $curlArgs.Add('-sS')
        $curlArgs.Add('-X')
        $curlArgs.Add($method)
        $curlArgs.Add('--max-time')
        $curlArgs.Add("$timeoutSec")
        $curlArgs.Add('--connect-timeout')
        $curlArgs.Add([Math]::Min(30, $timeoutSec).ToString())

        if ($uri -match '^https:') {
            $curlArgs.Add('--cacert')
            $curlArgs.Add($this.Ca.Path())
        }

        if ($Params.ContainsKey('Headers') -and $Params.Headers) {
            foreach ($key in @($Params.Headers.Keys)) {
                $name = [string]$key
                if ($name -match '^(Content-Type|Content-Length)$') { continue }
                $curlArgs.Add('-H')
                $curlArgs.Add("${name}: $($Params.Headers[$key])")
            }
        }

        $tmpDir = $null
        try {
            if ($Params.ContainsKey('Form') -and $null -ne $Params.Form) {
                foreach ($key in @($Params.Form.Keys)) {
                    $val = $Params.Form[$key]
                    if ($val -is [System.IO.FileInfo] -or ($val -is [string] -and (Test-Path -LiteralPath ([string]$val) -PathType Leaf))) {
                        $path = if ($val -is [System.IO.FileInfo]) { $val.FullName } else { [string]$val }
                        $curlArgs.Add('-F')
                        $curlArgs.Add("$key=@$path")
                    }
                    else {
                        $curlArgs.Add('-F')
                        $curlArgs.Add("$key=$val")
                    }
                }
            }
            elseif ($Params.ContainsKey('InFile') -and $Params.InFile) {
                $path = [string]$Params.InFile
                if ($Params.ContainsKey('ContentType') -and $Params.ContentType) {
                    $curlArgs.Add('-H')
                    $curlArgs.Add("Content-Type: $($Params.ContentType)")
                }
                $curlArgs.Add('--data-binary')
                $curlArgs.Add("@$path")
            }
            elseif ($Params.ContainsKey('Body') -and $null -ne $Params.Body) {
                $contentType = if ($Params.ContainsKey('ContentType') -and $Params.ContentType) {
                    [string]$Params.ContentType
                }
                elseif ($Params.ContainsKey('Headers') -and $Params.Headers -and $Params.Headers['Content-Type']) {
                    [string]$Params.Headers['Content-Type']
                }
                else {
                    'application/json'
                }
                $curlArgs.Add('-H')
                $curlArgs.Add("Content-Type: $contentType")
                $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('http-' + [guid]::NewGuid().ToString('n'))
                New-Item -ItemType Directory -Path $tmpDir | Out-Null
                $bodyFile = Join-Path $tmpDir 'body'
                [IO.File]::WriteAllText($bodyFile, [string]$Params.Body)
                $curlArgs.Add('--data-binary')
                $curlArgs.Add("@$bodyFile")
            }

            $outFile = $null
            if ($Params.ContainsKey('OutFile') -and $Params.OutFile) {
                $outFile = [string]$Params.OutFile
            }
            else {
                if (-not $tmpDir) {
                    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('http-' + [guid]::NewGuid().ToString('n'))
                    New-Item -ItemType Directory -Path $tmpDir | Out-Null
                }
                $outFile = Join-Path $tmpDir 'response'
            }

            $curlArgs.Add('-o')
            $curlArgs.Add($outFile)
            $curlArgs.Add('-w')
            $curlArgs.Add('%{http_code}')
            $curlArgs.Add($uri)

            $codeText = & ($this.Curl()) @curlArgs
            if ($LASTEXITCODE -ne 0) {
                throw "[!] curl failed ($LASTEXITCODE) for ${uri}"
            }
            $code = 0
            if (-not [int]::TryParse([string]$codeText, [ref]$code)) {
                throw "[!] curl returned non-HTTP status '$codeText' for ${uri}"
            }

            if ($Params.ContainsKey('OutFile') -and $Params.OutFile) {
                if ($code -lt 200 -or $code -ge 300) {
                    throw "[!] HTTP $code for ${uri}"
                }
                return $null
            }

            $text = ''
            if (Test-Path -LiteralPath $outFile) {
                $text = [IO.File]::ReadAllText($outFile)
            }
            if ($code -lt 200 -or $code -ge 300) {
                $hint = if ($text.Length -gt 300) { $text.Substring(0, 300) + '...' } else { $text }
                throw "[!] HTTP $code for ${uri}: $hint"
            }
            if ([string]::IsNullOrWhiteSpace($text)) { return $null }
            try { return ($text | ConvertFrom-Json) }
            catch { return $text }
        }
        finally {
            if ($tmpDir -and (Test-Path -LiteralPath $tmpDir)) {
                Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

# SIG # Begin signature block
# MIIHBQYJKoZIhvcNAQcCoIIG9jCCBvICAQMxDTALBglghkgBZQMEAgEwewYKKwYB
# BAGCNwIBBKBtBGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDKom9vk1EoM/yx
# 3RAsigbC3MKG8HRqTffj380E58PtpqCCA1QwggNQMIIC9qADAgECAhEAn7eSCz3E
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
# KwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIIWHYIhr
# 8DmN8aTiLeRUMEzAguUrG3c0ys621Fe/A38MMAsGCSqGSIb3DQEBAQSCAgBA05El
# BX4IHvcni++DxVodXaZa7Nu50mO6i+a9lBJZtYJInCCeoW30e7PkhmInLkS/+9rB
# gc72LlJ10oBq0yGQbKprf7eH1H/nrih8saJfK3tv7c2MgnMH2+aMVx5S2XoL4ZN/
# bJup9uHanahcVwejqAyTrNo0LETUw7oJ//qvGWjiu6syi4qQ5ahWncF565r3WjwG
# KgJFzqpzlQx9r0v8F2Gc29Xr8UylulkMABZzndSRslBoKHy6R7jrCHXqGprzFObf
# zrUqWbYa3xHlC/s4HNMYx62IhzWHyBidw1Yh83ryTBMSamtmt7vbvxupl1eZ9AXQ
# svtUfSFSeJnsQDtJGy/q8JRZdR9x6cZGR08pdWJTFoZWChKJVkOQwzn0PAkpNe6E
# 5dYkqXF56XcdrtT6Yf8u1fJUM1dx6YFxfG5sEj9Et6BVmcLtfweShmQvNEjTw4cc
# H6/y2Cwbw6nfFlpSI29pb+EV+Var5MRKh6SvtD6vlEzJ23xLDNK0aQIOAPM1eDhN
# dd7MOcJKhFJqQ0xplupxQqpHRHs+UX0m+LAY+Gep1G9vAfoAWIdlWvaDf8dbvKnu
# gg3xFJzaztgAsUl0bM6vLKcW7K1Arf95G+nbSyN+N0tdbjC6g8j5NvSQkuE4nyxM
# 2OIlo/wbrFYOux9OktGvMxxioxcENSGCwQ2JlqErMCkGDCsGAQQBgoxMCgABAzEZ
# BBdodHRwczovL25vdHRpbmZyYS5jby51aw==
# SIG # End signature block
