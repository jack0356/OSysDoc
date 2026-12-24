// OSysDoc.exe: programi kendi simgesiyle, yonetici izniyle acar. Asil program OSysDoc.ps1'dir.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("OSysDoc")]
[assembly: AssemblyProduct("OSysDoc")]
[assembly: AssemblyDescription("Operating System Maintenance Doctor")]
[assembly: AssemblyCompany("OSysDoc")]
[assembly: AssemblyCopyright("MIT License")]
[assembly: AssemblyVersion("0.10.0.0")]
[assembly: AssemblyFileVersion("0.10.0.0")]

static class Baslatici
{
    [STAThread]
    static int Main(string[] arg)
    {
        string betik = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "OSysDoc.ps1");
        string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        try
        {
            if (!File.Exists(betik)) throw new FileNotFoundException(betik);
            var b = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -File \"" + betik + "\"" + (arg.Length > 0 && arg[0] == "-Yoneticisiz" ? " -Yoneticisiz" : ""));
            b.UseShellExecute = false; b.CreateNoWindow = true;
            // PowerShell 7 icinden acilirsa onun modul yolu Windows PowerShell'i bozar.
            b.EnvironmentVariables.Remove("PSModulePath");
            Process.Start(b);
            return 0;
        }
        catch (Exception h) { MessageBox.Show(h.Message, "OSysDoc", MessageBoxButtons.OK, MessageBoxIcon.Error); return 1; }
    }
}
