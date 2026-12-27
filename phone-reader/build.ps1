param([string]$Work,[string]$Out,[switch]$AndroidOnly)
$ErrorActionPreference='Stop'
if(!$Work -or !$Out){throw 'Pass -Work and -Out directories.'}
$Work=[IO.Path]::GetFullPath($Work)
$Out=[IO.Path]::GetFullPath($Out)
$build=Join-Path $Work ([guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $Work,$Out,"$build/classes" | Out-Null
$env:JAVA_HOME="C:\Program Files\Java\jdk-17"
$env:Path="$env:JAVA_HOME\bin;$env:Path"
$sdk="$env:LOCALAPPDATA\Android\Sdk"
$bt="$sdk\build-tools\36.1.0"
$lib="$sdk\platforms\android-36\android.jar"
function Invoke-BuildStep($tool) {
    & $tool @args
    if($LASTEXITCODE){throw "$tool failed ($LASTEXITCODE)"}
}
Push-Location "$PSScriptRoot/android"
try{
    Invoke-BuildStep "$bt\aapt2.exe" compile --dir res -o "$build/resources.zip"
    Invoke-BuildStep "$bt\aapt2.exe" link -I $lib -o "$build/raw.apk" --manifest AndroidManifest.xml "$build/resources.zip"
    Invoke-BuildStep javac.exe -encoding UTF-8 -source 8 -target 8 -bootclasspath "$bt\core-lambda-stubs.jar;$lib" -d "$build/classes" Reader.java
    Invoke-BuildStep jar.exe cf "$build/app.jar" -C "$build/classes" .
    Invoke-BuildStep "$bt\d8.bat" --min-api 26 --lib $lib --output $build "$build/app.jar"
    Invoke-BuildStep jar.exe uf "$build/raw.apk" -C $build classes.dex
    Invoke-BuildStep "$bt\zipalign.exe" -f 4 "$build/raw.apk" "$build/aligned.apk"
    $key="$Work/tap.p12"
    $pass="$Work/tap.secure"
    if(!(Test-Path $key)){
        $secret=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N')
        $secret | ConvertTo-SecureString -AsPlainText -Force | ConvertFrom-SecureString | Set-Content $pass
        $env:TAP_KEY_PASS=$secret
        Invoke-BuildStep keytool.exe -genkeypair -keystore $key -storetype PKCS12 -alias tap -keyalg RSA -keysize 3072 -validity 10000 '-storepass:env' TAP_KEY_PASS -dname 'CN=Bayshore Tap'
    } else {
        $env:TAP_KEY_PASS=[Net.NetworkCredential]::new('',((Get-Content $pass) | ConvertTo-SecureString)).Password
    }
    $apk="$Out/BayshoreTap.apk"
    Invoke-BuildStep "$bt\apksigner.bat" sign --ks $key --ks-pass env:TAP_KEY_PASS --v4-signing-enabled false --out $apk "$build/aligned.apk"
    Invoke-BuildStep "$bt\apksigner.bat" verify --verbose $apk
} finally {Remove-Item Env:TAP_KEY_PASS -ErrorAction SilentlyContinue; Pop-Location}
if(!$AndroidOnly){
    Invoke-BuildStep "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /r:System.Web.Extensions.dll /r:System.Security.dll "/out:$Out\BayshoreTap.exe" "$PSScriptRoot\Companion.cs" "$PSScriptRoot\Manager.cs"
}
