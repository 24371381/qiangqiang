#requires -Version 7.5
[CmdletBinding()]
param(
    [ValidatePattern('^\d+\.\d+\.\d+$')][string]$PreviousVersion,
    [switch]$UseBuiltApk,
    [switch]$Publish
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$repository = '24371381/qiangqiang'
$api = "https://api.github.com/repos/$repository"
$originalPythonPath = $env:PYTHONPATH
Push-Location -LiteralPath $root
try {
    function Get-Digest([string]$Path) {
        (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    function Get-Asset([string]$Path) {
        [ordered]@{size=(Get-Item -LiteralPath $Path).Length; sha256=(Get-Digest $Path)}
    }
    $versionLine = Get-Content -LiteralPath 'pubspec.yaml' | Where-Object { $_ -match '^version:' }
    if ($versionLine -notmatch '^version:\s+(\d+\.\d+\.\d+)\+(\d+)\s*$') { throw 'Invalid pubspec version' }
    $version = $Matches[1]
    $code = [int]$Matches[2]
    $tag = "v$version"
    $notes = (Get-Content -Raw -Encoding utf8 -LiteralPath "docs/releases/$tag.md").Trim()
    if ($PreviousVersion -and [version]$PreviousVersion -ge [version]$version) { throw 'PreviousVersion must be older' }
    if ($Publish) {
        $remote = git remote get-url --push origin
        if ($remote -notin @("git@github.com:$repository.git","https://github.com/$repository.git")) {throw 'Unexpected origin'}
        if ((git branch --show-current) -ne 'main' -or (git status --porcelain)) { throw 'Commit reviewed changes on main before publishing' }
    }
    if (!$UseBuiltApk) {
        & flutter.bat pub get
        & dart.bat analyze
        & flutter.bat test --no-pub
        & flutter.bat build apk --release --no-pub
    }
    $sdk = $env:ANDROID_HOME
    if (!$sdk) { $sdk = ((Get-Content android/local.properties | Where-Object { $_ -like 'sdk.dir=*' }) -replace '^sdk.dir=','').Replace('\\','\') }
    $tools = Get-ChildItem -Directory -LiteralPath "$sdk/build-tools" | Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    $source = 'build/app/outputs/flutter-apk/app-release.apk'
    $certPath = Join-Path $root 'signing/qiangqiang.p12'
    $pass = [IO.File]::ReadAllText((Join-Path $root 'signing/password.txt')).Trim()
    $cert = [Security.Cryptography.X509Certificates.X509CertificateLoader]::LoadPkcs12FromFile($certPath,$pass,[Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet)
    $fingerprint = $cert.GetCertHashString([Security.Cryptography.HashAlgorithmName]::SHA256)
    function Test-SignedApk([string]$Path,[string]$Name) {
        $certs = & "$($tools.FullName)/apksigner.bat" verify --print-certs $Path
        if (!($certs -match "SHA-256 digest: $fingerprint$")) { throw "Signing certificate mismatch for $Path" }
        $badging = & "$($tools.FullName)/aapt.exe" dump badging $Path
        if ($badging[0] -notmatch "^package: name='app\.qiangqiang\.fit' versionCode='(\d+)' versionName='([^']+)'") { throw "Unexpected package $Path" }
        if ($Matches[2] -ne $Name) {throw 'APK version does not match file name'}
        return [int]$Matches[1]
    }
    if ((Test-SignedApk $source $version) -ne $code) { throw 'Unexpected build number' }
    New-Item -ItemType Directory -Force -Path dist | Out-Null
    $apk = "dist/qiangqiang-$version.apk"
    Copy-Item -LiteralPath $source -Destination $apk
    $files = @($apk)
    $patches = @()
    if ($PreviousVersion) {
        $old = "dist/qiangqiang-$PreviousVersion.apk"
        if (!(Test-Path -LiteralPath $old)) {
            Invoke-WebRequest -Uri "https://github.com/$repository/releases/download/v$PreviousVersion/qiangqiang-$PreviousVersion.apk" -OutFile $old
        }
        if ((Test-SignedApk $old $PreviousVersion) -ge $code) { throw 'Build number must increase' }
        $patch = "dist/qiangqiang-$PreviousVersion-to-$version.bsdiff"
        $env:PYTHONPATH = Join-Path $root 'build/patch-tools'
        if (!(Test-Path -LiteralPath "$env:PYTHONPATH/bsdiff4")) {
            & python.exe -m pip install --only-binary=:all: --target $env:PYTHONPATH bsdiff4==1.2.6
        }
        & python.exe tool/delta.py $old $apk $patch
        if ((Get-Item $patch).Length -lt (Get-Item $apk).Length) {
            $entry = Get-Asset $patch
            $entry['from'] = $PreviousVersion
            $entry['baseSha256'] = Get-Digest $old
            $patches += $entry
            $files += $patch
        }
    }
    $payload = [ordered]@{schema=1; package='app.qiangqiang.fit'; channel='stable'; version=$version; versionCode=$code; notes=$notes; apk=(Get-Asset $apk); patches=$patches}
    $bytes = [Text.Encoding]::UTF8.GetBytes(($payload | ConvertTo-Json -Depth 8 -Compress))
    if ($bytes.Length -gt 64000) {throw 'Release notes too large'}
    $rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
    $algorithm = [Security.Cryptography.HashAlgorithmName]::SHA256
    $padding = [Security.Cryptography.RSASignaturePadding]::Pkcs1
    $signature = $rsa.SignData($bytes,$algorithm,$padding)
    if (!$rsa.VerifyData($bytes,$signature,$algorithm,$padding)) {throw 'Manifest verification failed'}
    $rsa.Dispose()
    $cert.Dispose()
    $envelope = [ordered]@{payload=[Convert]::ToBase64String($bytes);signature=[Convert]::ToBase64String($signature)}
    $envelope | ConvertTo-Json | Set-Content -LiteralPath dist/latest.json -Encoding utf8NoBOM
    # Allow a single public API request to verify the version even when
    # github.com or the release asset host is unreachable. Keep latest.json
    # for existing clients and fall back to it for unusually long notes.
    $releaseBody = "$notes`n`n<!-- qiangqiang-update-v1 $($envelope | ConvertTo-Json -Compress) -->"
    if ($releaseBody.Length -gt 100000) { $releaseBody = $notes }
    [IO.File]::WriteAllText((Join-Path $root 'build/release-body.md'), $releaseBody)
    $files += 'dist/latest.json'
    $files | ForEach-Object { "$(Get-Digest $_)  $([IO.Path]::GetFileName($_))" } | Set-Content -LiteralPath dist/SHA256.txt -Encoding ascii
    $files += 'dist/SHA256.txt'
    Get-Content dist/SHA256.txt
    if (!$Publish) { return }

    # Only a clean, signed build can reach the publishing step.
    if (git status --porcelain) {throw 'Build changed tracked files'}
    $token = $env:GH_TOKEN
    if (!$token) {
        $login = "protocol=https`nhost=github.com`nusername=24371381`n`n" | git credential fill
        $token = ($login | Where-Object { $_.StartsWith('password=') } | Select-Object -First 1).Substring(9)
    }
    if (!$token) {throw 'GitHub login required'}
    $headers = @{Authorization="Bearer $token"; Accept='application/vnd.github+json'; 'User-Agent'='qiangqiang-release'}
    $releases = Invoke-RestMethod -Uri "$api/releases?per_page=100" -Headers $headers
    $draft = $releases | Where-Object tag_name -eq $tag | Select-Object -First 1
    if ($draft -and !$draft.draft) {throw 'This version is already public'}
    if (git tag --list $tag) {
        if ((git rev-list -1 $tag) -ne (git rev-parse HEAD)) {throw 'Tag belongs to another revision'}
    } else {
        git tag -a $tag -m "强强 $tag"
    }
    git push --atomic origin main "refs/tags/$tag"
    if (!$draft) {
        $body = @{tag_name=$tag;name="强强 $tag";body=$releaseBody;draft=$true;prerelease=$false} | ConvertTo-Json
        $draft = Invoke-RestMethod -Method Post -Uri "$api/releases" -Headers $headers -ContentType 'application/json; charset=utf-8' -Body $body
    }
    $upload = "https://uploads.github.com/repos/$repository/releases/$($draft.id)/assets"
    foreach ($path in $files) {
        $name = [IO.Path]::GetFileName($path)
        $asset = $draft.assets | Where-Object name -eq $name | Select-Object -First 1
        if (!$asset) {
            $type = switch ([IO.Path]::GetExtension($path)) {
                '.apk' {'application/vnd.android.package-archive'}
                '.json' {'application/json'}
                '.txt' {'text/plain'}
                default {'application/octet-stream'}
            }
            $asset = Invoke-RestMethod -Uri "${upload}?name=$name" -Headers $headers -Method Post -ContentType $type -InFile $path -TimeoutSec 240
        }
        if ($asset.state -ne 'uploaded' -or $asset.digest -ne "sha256:$(Get-Digest $path)") { throw "Remote asset mismatch: $name" }
        Write-Output "Verified $name"
    }
    $body = @{draft=$false;prerelease=$false;make_latest='true';body=$releaseBody} | ConvertTo-Json
    $published = Invoke-RestMethod -Method Patch -Uri "$api/releases/$($draft.id)" -Headers $headers -ContentType 'application/json; charset=utf-8' -Body $body
    Write-Output $published.html_url
} finally {
    $env:PYTHONPATH = $originalPythonPath
    Pop-Location
}
