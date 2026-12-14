param([Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$dest=Join-Path $PWD "releases\$Version"
if(Test-Path $dest){throw "Version already exists: $dest"}
dotnet run --project Tests -c Release
if($LASTEXITCODE){throw 'Tests failed'}
$stage=Join-Path $PWD ("Host\obj\package-"+[guid]::NewGuid())
dotnet publish Host -c Release -r win-x64 --self-contained -p:Version=$Version -o "$stage\pub"
if($LASTEXITCODE){throw 'Publish failed'}
Copy-Item Uninstall.ps1 "$stage\pub"
Copy-Item setup.manifest $stage
(Get-Content Setup.cs -Raw).Replace('"0.2.0"',('"'+$Version+'"')) | Set-Content "$stage\Setup.cs" -Encoding UTF8
Push-Location $stage
try{
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 [IO.Compression.ZipFile]::CreateFromDirectory("$stage\pub","$stage\payload.zip")
 & "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /target:winexe /platform:x64 /win32manifest:setup.manifest /resource:payload.zip,payload /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /out:DualNet-Setup-x64.exe Setup.cs
 if($LASTEXITCODE){throw 'Installer failed'}
 Compress-Archive DualNet-Setup-x64.exe DualNet-Windows.zip -CompressionLevel NoCompression
 New-Item -ItemType Directory $dest | Out-Null
 Copy-Item DualNet-Setup-x64.exe,DualNet-Windows.zip $dest
}finally{Pop-Location}
