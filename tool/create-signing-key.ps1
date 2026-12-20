$ErrorActionPreference = 'Stop'
$directory = Join-Path $PSScriptRoot '..\signing'
$keyFile = Join-Path $directory 'qiangqiang.p12'
$passwordFile = Join-Path $directory 'password.txt'
if ((Test-Path -LiteralPath $keyFile) -or (Test-Path -LiteralPath $passwordFile)) {
    throw 'Existing signing files found. Keep them for updates.'
}
New-Item -ItemType Directory -Path $directory -Force | Out-Null
$random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 32
$random.GetBytes($bytes)
$random.Dispose()
[IO.File]::WriteAllText($passwordFile, [Convert]::ToBase64String($bytes))
& keytool.exe -genkeypair -alias qiangqiang -keyalg RSA -keysize 3072 -validity 10000 -storetype PKCS12 -keystore $keyFile -storepass:file $passwordFile -dname 'CN=Qiangqiang Android'
if ($LASTEXITCODE -ne 0) { throw 'Failed to create signing key.' }
