// WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
// Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
//
// WTS .NET installer (per-user, no admin rights).
//   WTS-Setup-NET.exe             interactive install (license page, options)
//   WTS-Setup-NET.exe /S          silent install (with the Windows Terminal profile)
//   WTS-Setup-NET.exe /S /noprofile   silent install without the Windows Terminal profile
//   WTS-Setup-NET.exe /uninstall  uninstall (this is what "Apps > WTS > Uninstall" runs)
//   add /S to /uninstall for a silent uninstall (settings are kept)
using System.Diagnostics;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Text.Json;
using Microsoft.Win32;

namespace WTS.Setup;

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        var a = new HashSet<string>(args.Select(x => x.ToLowerInvariant()));
        bool silent = a.Contains("/s") || a.Contains("/silent") || a.Contains("-s");
        try
        {
            if (a.Contains("/uninstall-run")) return Installer.RunUninstall(silent);
            if (a.Contains("/uninstall")) return Installer.StartUninstall(silent);
            if (silent)
            {
                Installer.Install(!a.Contains("/noprofile"));
                return 0;
            }
            Application.Run(new SetupForm());
            return 0;
        }
        catch (Exception ex)
        {
            if (!silent) MessageBox.Show(ex.Message, Installer.AppName + " Setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}

internal static class Installer
{
    public const string AppName = "WTS";
    public const string Version = "1.0.0";
    public const string Publisher = "OSden GK init";
    public const string Url = "https://github.com/osdenprog/WTS";
    public const string FragmentGuid = "{7d3a6b52-9c1e-4f0a-8e55-2b6f1c0d4a7e}";
    private const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\WTS";
    private const string AppKey = @"Software\WTS";

    public static string DefaultDir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", AppName);

    public static string FragmentDir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                     "Microsoft", "Windows Terminal", "Fragments", AppName);

    public static string SettingsDir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), AppName);

    private static Stream OpenPayload()
    {
        var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip");
        if (s == null) throw new InvalidOperationException("Installer payload is missing (build it with build-installer.bat).");
        return s;
    }

    public static string ReadLicense()
    {
        try
        {
            using var zip = new ZipArchive(OpenPayload(), ZipArchiveMode.Read);
            var e = zip.GetEntry("LICENSE");
            if (e == null) return "See the LICENSE file after installation.";
            using var r = new StreamReader(e.Open(), Encoding.UTF8);
            return r.ReadToEnd().Replace("\r\n", "\n").Replace("\n", "\r\n");
        }
        catch { return "See the LICENSE file after installation."; }
    }

    public static void Install(bool addProfile)
    {
        string dir = DefaultDir;
        Directory.CreateDirectory(dir);

        // 1. Extract the payload (module, license, docs).
        string root = Path.GetFullPath(dir) + Path.DirectorySeparatorChar;
        using (var zip = new ZipArchive(OpenPayload(), ZipArchiveMode.Read))
        {
            foreach (var e in zip.Entries)
            {
                string rel = e.FullName.Replace('/', Path.DirectorySeparatorChar).Replace('\\', Path.DirectorySeparatorChar);
                if (rel.Length == 0 || rel.EndsWith(Path.DirectorySeparatorChar)) continue;   // directory entry
                string target = Path.GetFullPath(Path.Combine(dir, rel));
                if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase)) continue;   // zip-slip guard
                Directory.CreateDirectory(Path.GetDirectoryName(target));
                e.ExtractToFile(target, true);
            }
        }

        // 2. Keep a copy of this exe as the uninstaller.
        string self = Environment.ProcessPath;
        string uninstaller = Path.Combine(dir, "WTS-Setup.exe");
        if (!string.IsNullOrEmpty(self) && !string.Equals(Path.GetFullPath(self), Path.GetFullPath(uninstaller), StringComparison.OrdinalIgnoreCase))
            File.Copy(self, uninstaller, true);

        // 3. Windows Terminal profile fragment (the "plugin"): show/hide it in WT settings.
        if (addProfile) WriteFragment(dir); else DeleteDirectory(FragmentDir);

        // 4. Register in Apps & features / Programs and Features (current user).
        long sizeKb = 0;
        foreach (var f in new DirectoryInfo(dir).EnumerateFiles("*", SearchOption.AllDirectories)) sizeKb += f.Length / 1024;
        using (var k = Registry.CurrentUser.CreateSubKey(UninstallKey))
        {
            k.SetValue("DisplayName", AppName);
            k.SetValue("DisplayVersion", Version);
            k.SetValue("Publisher", Publisher);
            k.SetValue("InstallLocation", dir);
            k.SetValue("DisplayIcon", uninstaller);
            k.SetValue("URLInfoAbout", Url);
            k.SetValue("HelpLink", Url + "/issues");
            k.SetValue("UninstallString", "\"" + uninstaller + "\" /uninstall");
            k.SetValue("QuietUninstallString", "\"" + uninstaller + "\" /uninstall /S");
            k.SetValue("NoModify", 1, RegistryValueKind.DWord);
            k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
            k.SetValue("EstimatedSize", (int)Math.Min(sizeKb, int.MaxValue), RegistryValueKind.DWord);
            k.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd"));
        }
        using (var k = Registry.CurrentUser.CreateSubKey(AppKey))
        {
            k.SetValue("InstallDir", dir);
            k.SetValue("Version", Version);
        }
    }

    private static void WriteFragment(string dir)
    {
        string psd1 = Path.Combine(dir, AppName, AppName + ".psd1").Replace("'", "''");
        bool pwsh = (Environment.GetEnvironmentVariable("PATH") ?? "")
            .Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
            .Any(p => { try { return File.Exists(Path.Combine(p.Trim('"'), "pwsh.exe")); } catch { return false; } });
        string shell = pwsh ? "pwsh.exe" : "powershell.exe";
        string cmd = shell + " -NoLogo -NoExit -ExecutionPolicy Bypass -Command \"Import-Module '" + psd1 + "'; Enable-WTS\"";
        var json = new
        {
            profiles = new[]
            {
                new
                {
                    name = "PowerShell + WTS",
                    guid = FragmentGuid,
                    commandline = cmd,
                    startingDirectory = "%USERPROFILE%",
                    icon = "ms-appx:///ProfileIcons/{574e775e-4f2a-5b96-ac1e-a2962a402336}.png",
                    hidden = false
                }
            }
        };
        Directory.CreateDirectory(FragmentDir);
        File.WriteAllText(Path.Combine(FragmentDir, "wts.json"),
            JsonSerializer.Serialize(json, new JsonSerializerOptions { WriteIndented = true }),
            new UTF8Encoding(false));
    }

    // Called by "Apps > WTS > Uninstall". The running exe lives in the install folder, so it copies
    // itself to %TEMP%, starts that copy (/uninstall-run) and exits; the copy does the real work.
    public static int StartUninstall(bool silent)
    {
        if (!silent && MessageBox.Show("Uninstall " + AppName + " " + Version + " from this computer?", AppName + " Setup",
                MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return 0;
        string tmp = Path.Combine(Path.GetTempPath(), "WTS-Uninstall-" + Guid.NewGuid().ToString("N") + ".exe");
        File.Copy(Environment.ProcessPath, tmp, true);
        Process.Start(new ProcessStartInfo(tmp, "/uninstall-run" + (silent ? " /S" : "")) { UseShellExecute = false });
        return 0;
    }

    public static int RunUninstall(bool silent)
    {
        string self = Environment.ProcessPath;
        string dir = DefaultDir;
        using (var k = Registry.CurrentUser.OpenSubKey(AppKey))
            if (k?.GetValue("InstallDir") is string d && d.Length > 0) dir = d;

        bool deleteSettings = false;
        if (!silent && Directory.Exists(SettingsDir))
            deleteSettings = MessageBox.Show("Also delete your WTS settings?\n" + SettingsDir, AppName + " Setup",
                MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes;

        Thread.Sleep(800);                       // let the original uninstaller exit
        DeleteDirectory(dir);
        DeleteDirectory(FragmentDir);
        if (deleteSettings) DeleteDirectory(SettingsDir);
        try { Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false); } catch { }
        try { Registry.CurrentUser.DeleteSubKeyTree(AppKey, false); } catch { }

        if (!silent) MessageBox.Show(AppName + " was uninstalled.", AppName + " Setup", MessageBoxButtons.OK, MessageBoxIcon.Information);

        // Remove this temporary copy after it exits.
        try
        {
            Process.Start(new ProcessStartInfo("cmd.exe", "/c ping 127.0.0.1 -n 3 >nul & del /f /q \"" + self + "\"")
            { CreateNoWindow = true, UseShellExecute = false });
        }
        catch { }
        return 0;
    }

    private static void DeleteDirectory(string path)
    {
        for (int i = 0; i < 5; i++)
        {
            try { if (Directory.Exists(path)) Directory.Delete(path, true); return; }
            catch { Thread.Sleep(400); }
        }
    }
}

internal sealed class SetupForm : Form
{
    private readonly CheckBox _accept = new() { Text = "I accept the license terms", AutoSize = true };
    private readonly CheckBox _profile = new()
    {
        Text = "Add the Windows Terminal profile \"PowerShell + WTS\" (hide or show it in Windows Terminal settings to turn WTS off or on)",
        AutoSize = false, Checked = true
    };
    private readonly Button _install = new() { Text = "Install", Enabled = false, Width = 100, Height = 30 };
    private readonly Button _cancel = new() { Text = "Cancel", Width = 100, Height = 30 };

    public SetupForm()
    {
        Text = Installer.AppName + " " + Installer.Version + " Setup";
        ClientSize = new Size(620, 470);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        Font = new Font("Segoe UI", 9F);

        var title = new Label
        {
            Text = "Install " + Installer.AppName + " " + Installer.Version,
            Font = new Font("Segoe UI", 15F, FontStyle.Bold), AutoSize = true, Location = new Point(16, 12)
        };
        var sub = new Label
        {
            Text = "Autosuggest popup for PowerShell in Windows Terminal. Original idea and base code by " + Installer.Publisher + ".",
            AutoSize = false, Location = new Point(18, 48), Size = new Size(584, 20)
        };
        var lic = new TextBox
        {
            Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, BackColor = Color.White,
            Location = new Point(18, 76), Size = new Size(584, 250), Text = Installer.ReadLicense()
        };
        _accept.Location = new Point(18, 336);
        _profile.Location = new Point(18, 362);
        _profile.Size = new Size(584, 36);
        var dest = new Label
        {
            Text = "Installs for the current user to: " + Installer.DefaultDir + " (no administrator rights needed)",
            AutoSize = false, Location = new Point(18, 404), Size = new Size(584, 20), ForeColor = Color.DimGray
        };
        _install.Location = new Point(392, 428);
        _cancel.Location = new Point(502, 428);

        _accept.CheckedChanged += (s, e) => _install.Enabled = _accept.Checked;
        _cancel.Click += (s, e) => Close();
        _install.Click += (s, e) => DoInstall();

        Controls.AddRange(new Control[] { title, sub, lic, _accept, _profile, dest, _install, _cancel });
        AcceptButton = _install;
        CancelButton = _cancel;
    }

    private void DoInstall()
    {
        try
        {
            UseWaitCursor = true;
            _install.Enabled = false;
            Installer.Install(_profile.Checked);
            UseWaitCursor = false;
            MessageBox.Show(
                Installer.AppName + " is installed.\n\nOpen a NEW Windows Terminal tab and pick \"PowerShell + WTS\" from the dropdown" +
                (_profile.Checked ? "" : " (not added: you did not select the profile option; use Import-Module from the install folder)") +
                ".\n\nUninstall any time from Windows Settings > Apps > WTS.",
                Installer.AppName + " Setup", MessageBoxButtons.OK, MessageBoxIcon.Information);
            Close();
        }
        catch (Exception ex)
        {
            UseWaitCursor = false;
            _install.Enabled = true;
            MessageBox.Show("Installation failed:\n" + ex.Message, Installer.AppName + " Setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
