using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Zestage Presentation Studio Setup")]
[assembly: AssemblyDescription("Zestage Worship & Stage Presentation Studio Installer")]
[assembly: AssemblyCompany("Zestage Open Source Project")]
[assembly: AssemblyProduct("Zestage")]
[assembly: AssemblyVersion("1.0.0.6")]
[assembly: AssemblyFileVersion("1.0.0.6")]
[assembly: AssemblyInformationalVersion("1.0.0-beta.5+6")]

namespace ZestageSetup
{
    static class Program
    {
        public const string AppName = "Zestage";
        public const string AppVersion = "1.0.0-beta.5";
        public const string ExeName = "zestage.exe";
        public const string UninstallGuid = "{5D26C4E1-9876-4F1A-B7D4-73C85E482910}_is1";

        [STAThread]
        static int Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            bool isSilent = false;
            bool isUninstall = false;
            string customDir = null;

            for (int i = 0; i < args.Length; i++)
            {
                string arg = args[i];
                if (arg.Equals("/S", StringComparison.OrdinalIgnoreCase) ||
                    arg.Equals("/SILENT", StringComparison.OrdinalIgnoreCase) ||
                    arg.Equals("/VERYSILENT", StringComparison.OrdinalIgnoreCase) ||
                    arg.Equals("--silent", StringComparison.OrdinalIgnoreCase))
                {
                    isSilent = true;
                }
                else if (arg.Equals("/UNINSTALL", StringComparison.OrdinalIgnoreCase) ||
                         arg.Equals("--uninstall", StringComparison.OrdinalIgnoreCase))
                {
                    isUninstall = true;
                }
                else if (arg.StartsWith("/D=", StringComparison.OrdinalIgnoreCase) ||
                         arg.StartsWith("/DIR=", StringComparison.OrdinalIgnoreCase))
                {
                    int eq = arg.IndexOf('=');
                    if (eq >= 0 && eq + 1 < arg.Length)
                    {
                        customDir = arg.Substring(eq + 1).Trim('"');
                    }
                }
            }

            string defaultInstallDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs",
                AppName
            );
            string targetDir = string.IsNullOrWhiteSpace(customDir) ? defaultInstallDir : customDir;

            if (isUninstall)
            {
                return PerformUninstall(targetDir, isSilent);
            }

            if (isSilent)
            {
                try
                {
                    PerformInstall(targetDir, true, true, null);
                    return 0;
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine("Installation failed: " + ex.Message);
                    return 1;
                }
            }

            Application.Run(new SetupWizardForm(targetDir));
            return 0;
        }

        public static void PerformInstall(
            string installDir,
            bool createDesktopIcon,
            bool associateVpc,
            Action<int, string> onProgress)
        {
            if (onProgress != null) onProgress(5, "Preparing installation directory...");
            if (!Directory.Exists(installDir))
            {
                Directory.CreateDirectory(installDir);
            }

            Assembly asm = Assembly.GetExecutingAssembly();
            Stream payloadStream = asm.GetManifestResourceStream("payload.zip");
            if (payloadStream == null)
            {
                // Fallback if resource name was prefixed
                string[] names = asm.GetManifestResourceNames();
                foreach (string name in names)
                {
                    if (name.EndsWith("payload.zip", StringComparison.OrdinalIgnoreCase))
                    {
                        payloadStream = asm.GetManifestResourceStream(name);
                        break;
                    }
                }
            }

            if (payloadStream == null)
            {
                throw new InvalidOperationException("Embedded payload archive not found inside installer.");
            }

            string tempZip = Path.Combine(Path.GetTempPath(), "zestage_payload_" + Guid.NewGuid().ToString("N") + ".zip");
            try
            {
                if (onProgress != null) onProgress(15, "Unpacking Zestage studio archive...");
                using (payloadStream)
                using (FileStream fs = new FileStream(tempZip, FileMode.Create, FileAccess.Write))
                {
                    payloadStream.CopyTo(fs);
                }

                if (onProgress != null) onProgress(45, "Extracting application binaries & shaders...");
                ExtractZipOverwrite(tempZip, installDir, onProgress);
            }
            finally
            {
                if (File.Exists(tempZip))
                {
                    try { File.Delete(tempZip); } catch { }
                }
            }

            string installedExe = Path.Combine(installDir, ExeName);
            string uninstallerExe = Path.Combine(installDir, "Uninstall-Zestage.exe");

            if (onProgress != null) onProgress(80, "Registering uninstaller and system integration...");
            try
            {
                string selfPath = Process.GetCurrentProcess().MainModule.FileName;
                File.Copy(selfPath, uninstallerExe, true);
            }
            catch { }

            // Start Menu Shortcut
            string startMenuDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.Programs),
                AppName
            );
            if (!Directory.Exists(startMenuDir))
            {
                Directory.CreateDirectory(startMenuDir);
            }
            CreateShortcut(
                Path.Combine(startMenuDir, AppName + ".lnk"),
                installedExe,
                installDir,
                "Zestage Worship & Stage Presentation Studio"
            );

            // Desktop Shortcut
            if (createDesktopIcon)
            {
                string desktopPath = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                CreateShortcut(
                    Path.Combine(desktopPath, AppName + ".lnk"),
                    installedExe,
                    installDir,
                    "Zestage Worship & Stage Presentation Studio"
                );
            }

            // .vpc File Association (HKCU)
            if (associateVpc)
            {
                RegisterVpcAssociation(installedExe);
            }

            // Uninstall Registry Entry (HKCU)
            RegisterUninstallEntry(installDir, installedExe, uninstallerExe);

            if (onProgress != null) onProgress(100, "Installation complete!");
        }

        private static void ExtractZipOverwrite(string zipPath, string destinationDir, Action<int, string> onProgress)
        {
            using (ZipArchive archive = ZipFile.OpenRead(zipPath))
            {
                int total = Math.Max(1, archive.Entries.Count);
                int current = 0;
                foreach (ZipArchiveEntry entry in archive.Entries)
                {
                    current++;
                    string fullPath = Path.GetFullPath(Path.Combine(destinationDir, entry.FullName));
                    if (!fullPath.StartsWith(Path.GetFullPath(destinationDir), StringComparison.OrdinalIgnoreCase))
                    {
                        continue;
                    }

                    if (string.IsNullOrEmpty(entry.Name))
                    {
                        Directory.CreateDirectory(fullPath);
                        continue;
                    }

                    string parentDir = Path.GetDirectoryName(fullPath);
                    if (!string.IsNullOrEmpty(parentDir) && !Directory.Exists(parentDir))
                    {
                        Directory.CreateDirectory(parentDir);
                    }

                    entry.ExtractToFile(fullPath, true);
                    int pct = 45 + (int)((current / (double)total) * 32);
                    if (onProgress != null) onProgress(pct, "Installing: " + entry.Name);
                }
            }
        }

        private static void RegisterVpcAssociation(string exePath)
        {
            try
            {
                using (RegistryKey extKey = Registry.CurrentUser.CreateSubKey(@"Software\Classes\.vpc"))
                {
                    if (extKey != null) extKey.SetValue("", "Zestage.vpc");
                }
                using (RegistryKey progKey = Registry.CurrentUser.CreateSubKey(@"Software\Classes\Zestage.vpc"))
                {
                    if (progKey != null)
                    {
                        progKey.SetValue("", "Zestage Songbook Archive (.vpc)");
                        using (RegistryKey iconKey = progKey.CreateSubKey("DefaultIcon"))
                        {
                            if (iconKey != null) iconKey.SetValue("", "\"" + exePath + "\",0");
                        }
                        using (RegistryKey cmdKey = progKey.CreateSubKey(@"shell\open\command"))
                        {
                            if (cmdKey != null) cmdKey.SetValue("", "\"" + exePath + "\" \"%1\"");
                        }
                    }
                }
            }
            catch { }
        }

        private static void RegisterUninstallEntry(string installDir, string exePath, string uninstallerExe)
        {
            try
            {
                string keyPath = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + UninstallGuid;
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(keyPath))
                {
                    if (key == null) return;
                    key.SetValue("DisplayName", "Zestage Presentation Studio");
                    key.SetValue("DisplayVersion", AppVersion);
                    key.SetValue("Publisher", "Zestage Open Source Project");
                    key.SetValue("DisplayIcon", exePath);
                    key.SetValue("InstallLocation", installDir);
                    key.SetValue("UninstallString", "\"" + uninstallerExe + "\" /UNINSTALL \"/D=" + installDir + "\"");
                    key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                    key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                }
            }
            catch { }
        }

        private static int PerformUninstall(string installDir, bool isSilent)
        {
            if (!isSilent)
            {
                DialogResult res = MessageBox.Show(
                    "Are you sure you want to uninstall Zestage Presentation Studio from your computer?",
                    "Zestage Uninstaller",
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question
                );
                if (res != DialogResult.Yes) return 0;
            }

            try
            {
                string desktopShortcut = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
                    AppName + ".lnk"
                );
                if (File.Exists(desktopShortcut)) File.Delete(desktopShortcut);

                string startMenuDir = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.Programs),
                    AppName
                );
                if (Directory.Exists(startMenuDir)) Directory.Delete(startMenuDir, true);

                Registry.CurrentUser.DeleteSubKeyTree(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + UninstallGuid, false);
                Registry.CurrentUser.DeleteSubKeyTree(@"Software\Classes\Zestage.vpc", false);

                if (Directory.Exists(installDir))
                {
                    // Schedule directory cleanup via cmd after process exits
                    ProcessStartInfo psi = new ProcessStartInfo("cmd.exe",
                        "/C ping 127.0.0.1 -n 2 > nul & rmdir /S /Q \"" + installDir + "\"")
                    {
                        WindowStyle = ProcessWindowStyle.Hidden,
                        CreateNoWindow = true,
                        UseShellExecute = false
                    };
                    Process.Start(psi);
                }

                if (!isSilent)
                {
                    MessageBox.Show(
                        "Zestage has been uninstalled.",
                        "Zestage Uninstaller",
                        MessageBoxButtons.OK,
                        MessageBoxIcon.Information
                    );
                }
                return 0;
            }
            catch (Exception ex)
            {
                if (!isSilent)
                {
                    MessageBox.Show("Uninstall error: " + ex.Message, "Zestage Uninstaller", MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
                return 1;
            }
        }

        private static void CreateShortcut(string shortcutPath, string targetPath, string workingDir, string description)
        {
            try
            {
                IShellLink link = (IShellLink)new ShellLink();
                link.SetDescription(description);
                link.SetPath(targetPath);
                link.SetWorkingDirectory(workingDir);
                link.SetIconLocation(targetPath, 0);
                IPersistFile file = (IPersistFile)link;
                file.Save(shortcutPath, false);
            }
            catch { }
        }
    }

    [ComImport]
    [Guid("00021401-0000-0000-C000-000000000046")]
    internal class ShellLink
    {
    }

    [ComImport]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    [Guid("000214F9-0000-0000-C000-000000000046")]
    internal interface IShellLink
    {
        void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszFile, int cchMaxPath, out IntPtr pfd, int fFlags);
        void GetIDList(out IntPtr ppidl);
        void SetIDList(IntPtr pidl);
        void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszName, int cchMaxName);
        void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string pszName);
        void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszDir, int cchMaxPath);
        void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string pszDir);
        void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszArgs, int cchMaxPath);
        void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string pszArgs);
        void GetHotkey(out short pwHotkey);
        void SetHotkey(short wHotkey);
        void GetShowCmd(out int piShowCmd);
        void SetShowCmd(int iShowCmd);
        void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszIconPath, int cchIconPath, out int piIcon);
        void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string pszIconPath, int iIcon);
        void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string pszPathRel, int dwReserved);
        void Resolve(IntPtr hwnd, int fFlags);
        void SetPath([MarshalAs(UnmanagedType.LPWStr)] string pszFile);
    }

    internal sealed class SetupWizardForm : Form
    {
        private readonly TextBox _dirBox;
        private readonly CheckBox _chkDesktop;
        private readonly CheckBox _chkAssoc;
        private readonly CheckBox _chkLaunch;
        private readonly ProgressBar _progressBar;
        private readonly Label _statusLabel;
        private readonly Button _installBtn;
        private readonly Button _cancelBtn;
        private readonly Button _browseBtn;
        private bool _isInstalled = false;

        public SetupWizardForm(string defaultInstallDir)
        {
            Text = "Zestage Presentation Studio v" + Program.AppVersion + " Setup";
            Size = new Size(560, 410);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(13, 19, 26);
            ForeColor = Color.FromArgb(241, 245, 249);
            Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);

            try
            {
                Icon = Icon.ExtractAssociatedIcon(Process.GetCurrentProcess().MainModule.FileName);
            }
            catch { }

            Panel headerPanel = new Panel
            {
                Dock = DockStyle.Top,
                Height = 76,
                BackColor = Color.FromArgb(17, 24, 34)
            };

            Label titleLabel = new Label
            {
                Text = "ZESTAGE PRESENTATION STUDIO",
                Font = new Font("Segoe UI", 13f, FontStyle.Bold),
                ForeColor = Color.FromArgb(75, 226, 119),
                Location = new Point(22, 16),
                AutoSize = true
            };

            Label subtitleLabel = new Label
            {
                Text = "Next-Generation Worship, Scripture & NDI Broadcast Studio (v" + Program.AppVersion + ")",
                Font = new Font("Segoe UI", 9f, FontStyle.Regular),
                ForeColor = Color.FromArgb(148, 163, 184),
                Location = new Point(22, 42),
                AutoSize = true
            };

            headerPanel.Controls.Add(titleLabel);
            headerPanel.Controls.Add(subtitleLabel);
            Controls.Add(headerPanel);

            Label dirLabel = new Label
            {
                Text = "Destination Folder:",
                Location = new Point(22, 94),
                AutoSize = true,
                ForeColor = Color.FromArgb(203, 213, 225)
            };
            Controls.Add(dirLabel);

            _dirBox = new TextBox
            {
                Text = defaultInstallDir,
                Location = new Point(22, 118),
                Width = 410,
                BackColor = Color.FromArgb(22, 31, 44),
                ForeColor = Color.White,
                BorderStyle = BorderStyle.FixedSingle
            };
            Controls.Add(_dirBox);

            _browseBtn = new Button
            {
                Text = "Browse...",
                Location = new Point(442, 116),
                Size = new Size(88, 26),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(30, 41, 59),
                ForeColor = Color.White
            };
            _browseBtn.Click += (s, e) =>
            {
                using (FolderBrowserDialog fbd = new FolderBrowserDialog())
                {
                    fbd.SelectedPath = _dirBox.Text;
                    if (fbd.ShowDialog(this) == DialogResult.OK)
                    {
                        _dirBox.Text = Path.Combine(fbd.SelectedPath, Program.AppName);
                    }
                }
            };
            Controls.Add(_browseBtn);

            _chkDesktop = new CheckBox
            {
                Text = "Create a Desktop shortcut",
                Checked = true,
                Location = new Point(22, 160),
                AutoSize = true,
                ForeColor = Color.FromArgb(226, 232, 240)
            };
            Controls.Add(_chkDesktop);

            _chkAssoc = new CheckBox
            {
                Text = "Associate .vpc (VideoPsalm songbook archive) files with Zestage",
                Checked = true,
                Location = new Point(22, 188),
                AutoSize = true,
                ForeColor = Color.FromArgb(226, 232, 240)
            };
            Controls.Add(_chkAssoc);

            _chkLaunch = new CheckBox
            {
                Text = "Launch Zestage Studio after installation completes",
                Checked = true,
                Location = new Point(22, 216),
                AutoSize = true,
                ForeColor = Color.FromArgb(226, 232, 240)
            };
            Controls.Add(_chkLaunch);

            _statusLabel = new Label
            {
                Text = "Ready to install Zestage Presentation Studio on your computer.",
                Location = new Point(22, 258),
                Size = new Size(508, 20),
                ForeColor = Color.FromArgb(148, 163, 184)
            };
            Controls.Add(_statusLabel);

            _progressBar = new ProgressBar
            {
                Location = new Point(22, 282),
                Size = new Size(508, 20),
                Minimum = 0,
                Maximum = 100,
                Value = 0
            };
            Controls.Add(_progressBar);

            _installBtn = new Button
            {
                Text = "Install Now",
                Location = new Point(320, 324),
                Size = new Size(110, 34),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(75, 226, 119),
                ForeColor = Color.FromArgb(10, 22, 16),
                Font = new Font("Segoe UI", 9.5f, FontStyle.Bold)
            };
            _installBtn.Click += OnInstallClicked;
            Controls.Add(_installBtn);

            _cancelBtn = new Button
            {
                Text = "Cancel",
                Location = new Point(440, 324),
                Size = new Size(90, 34),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(30, 41, 59),
                ForeColor = Color.White
            };
            _cancelBtn.Click += (s, e) => Close();
            Controls.Add(_cancelBtn);
        }

        private async void OnInstallClicked(object sender, EventArgs e)
        {
            if (_isInstalled)
            {
                if (_chkLaunch.Checked)
                {
                    string exePath = Path.Combine(_dirBox.Text.Trim(), Program.ExeName);
                    if (File.Exists(exePath))
                    {
                        Process.Start(new ProcessStartInfo(exePath) { WorkingDirectory = _dirBox.Text.Trim() });
                    }
                }
                Close();
                return;
            }

            string targetDir = _dirBox.Text.Trim();
            bool createDesktop = _chkDesktop.Checked;
            bool assocVpc = _chkAssoc.Checked;

            _installBtn.Enabled = false;
            _browseBtn.Enabled = false;
            _dirBox.ReadOnly = true;
            _chkDesktop.Enabled = false;
            _chkAssoc.Enabled = false;

            try
            {
                await Task.Run(() =>
                {
                    Program.PerformInstall(targetDir, createDesktop, assocVpc, (pct, msg) =>
                    {
                        if (IsHandleCreated)
                        {
                            BeginInvoke((Action)(() =>
                            {
                                _progressBar.Value = Math.Min(100, Math.Max(0, pct));
                                _statusLabel.Text = msg;
                            }));
                        }
                    });
                });

                _isInstalled = true;
                _progressBar.Value = 100;
                _statusLabel.ForeColor = Color.FromArgb(75, 226, 119);
                _statusLabel.Text = "Zestage Presentation Studio installed to " + targetDir;
                _installBtn.Text = "Finish";
                _installBtn.Enabled = true;
                _cancelBtn.Visible = false;
            }
            catch (Exception ex)
            {
                _statusLabel.ForeColor = Color.FromArgb(248, 113, 113);
                _statusLabel.Text = "Error: " + ex.Message;
                _installBtn.Enabled = true;
                MessageBox.Show(this, "Installation failed:\n" + ex.Message, "Setup Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }
}

