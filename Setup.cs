using System;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Win32;
class Setup {
 static void Extract(string dest){
   using(var zip=new ZipArchive(Assembly.GetExecutingAssembly().GetManifestResourceStream("payload"))){
     zip.ExtractToDirectory(dest);
   }
 }
 [STAThread] static int Main(string[] args){
  try{
   string dest=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"DualNet");
   if(Directory.Exists(dest)) throw new Exception("DualNet folder already exists. Uninstall the previous version first.");
   if(MessageBox.Show("Install DualNet for all users?\n"+dest+"\nNetwork settings stay unchanged until you apply a profile.","DualNet Setup",MessageBoxButtons.OKCancel)!=DialogResult.OK)return 0;
   Extract(dest);
   string link=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonPrograms),"DualNet.lnk");
   dynamic shell=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
   dynamic shortcut=shell.CreateShortcut(link);
   shortcut.TargetPath=Path.Combine(dest,"DualNet.Host.exe");
   shortcut.WorkingDirectory=dest;
   shortcut.Save();
   using(var key=Registry.LocalMachine.CreateSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DualNet")){
     key.SetValue("DisplayName","DualNet");
     key.SetValue("DisplayVersion","0.2.0");
     key.SetValue("Publisher","DualNet");
     key.SetValue("DisplayIcon",shortcut.TargetPath);
     key.SetValue("UninstallString","\""+Environment.SystemDirectory+"\\WindowsPowerShell\\v1.0\\powershell.exe\" -NoProfile -File \""+dest+"\\Uninstall.ps1\"");
   }
   MessageBox.Show("Open DualNet from the Start menu. Keep the console open while using the app.","DualNet installed");
   return 0;
  }catch(Exception e){MessageBox.Show(e.Message,"DualNet Setup");return 1;}
 }
}
