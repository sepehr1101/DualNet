$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
try{
 if($PSScriptRoot -ne (Join-Path $env:ProgramFiles DualNet)){throw 'Invalid installation directory.'}
 if(Get-Process -Name DualNet.Host -ErrorAction SilentlyContinue){throw 'Close DualNet first.'}
 if([Windows.Forms.MessageBox]::Show('Restore network settings and remove DualNet?', 'DualNet','YesNo') -ne 'Yes'){exit}
 if(Test-Path (Join-Path $PSScriptRoot routes.json)){
   & "$PSHOME\powershell.exe" -NoProfile -File (Join-Path $PSScriptRoot Network.ps1) undo
   if($LASTEXITCODE){throw 'Restore failed. Check DualNet before uninstalling.'}
 }
 $link=Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'DualNet.lnk'
 if(Test-Path $link){Remove-Item -LiteralPath $link}
 Set-Location $env:SystemRoot
 Remove-Item -LiteralPath $PSScriptRoot -Force -Recurse
 Remove-Item -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DualNet'
}catch{[Windows.Forms.MessageBox]::Show($_.Exception.Message);exit 1}
