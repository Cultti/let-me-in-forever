using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

public sealed class LmifManifest
{
    public int Schema { get; set; }
    public string Repository { get; set; }
    public string Version { get; set; }
    public string Tag { get; set; }
    public string PackageName { get; set; }
    public long PackageSize { get; set; }
    public string Sha256 { get; set; }
}

public sealed class LmifUpdate
{
    public LmifManifest Manifest;
    public byte[] ManifestBytes, Signature;
}

public sealed class LmifInstallResult
{
    public bool Success, RolledBack;
}

public static class LmifUpdates
{
    public const string Repository = "Cultti/let-me-in-forever";
    public const long MaxPackageBytes = 50 * 1024 * 1024;
    private static readonly string[] Managed = { "src", "docs", "README.md", "LICENSE", "Start Let Me In Forever.cmd" };
    private static readonly string[] Required = {
        "src/LetMeInForever.ps1", "src/WowDetection.cs", "src/UpdateClient.cs",
        "src/UpdateWorker.ps1", "src/update-public-key.xml", "src/version.txt",
        "README.md", "LICENSE", "Start Let Me In Forever.cmd", "src/assets/actionbar.png",
        "docs/screenshots/alliance.png", "docs/screenshots/horde.png"
    };

    public static Version ParseVersion(string value)
    {
        if (value == null || !Regex.IsMatch(value, @"^v?\d{1,6}(\.\d{1,6}){0,3}$"))
            throw new InvalidDataException("Unsupported release version.");
        string[] parts = value.TrimStart('v').Split('.');
        int[] numbers = new int[4];
        for (int i = 0; i < parts.Length; i++) numbers[i] = Int32.Parse(parts[i]);
        return new Version(numbers[0], numbers[1], numbers[2], numbers[3]);
    }

    public static string HashFile(string file)
    {
        using (SHA256 sha = SHA256.Create())
        using (Stream stream = File.OpenRead(file))
            return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
    }

    public static LmifManifest VerifyManifest(byte[] bytes, byte[] signature, string publicKey, string currentVersion)
    {
        if (bytes == null || bytes.Length == 0 || bytes.Length > 65536 || signature == null || signature.Length > 1024)
            throw new InvalidDataException("Invalid update metadata.");
        using (RSACryptoServiceProvider rsa = new RSACryptoServiceProvider())
        {
            rsa.PersistKeyInCsp = false;
            rsa.FromXmlString(publicKey);
            if (rsa.KeySize < 3072 || !rsa.VerifyData(bytes, CryptoConfig.MapNameToOID("SHA256"), signature))
                throw new CryptographicException("Update signature verification failed.");
        }
        LmifManifest manifest = new JavaScriptSerializer().Deserialize<LmifManifest>(Encoding.UTF8.GetString(bytes));
        if (manifest == null || manifest.Schema != 1 || manifest.Repository != Repository ||
            manifest.Tag == null || !manifest.Tag.StartsWith("v", StringComparison.Ordinal) ||
            ParseVersion(manifest.Tag) != ParseVersion(manifest.Version) ||
            ParseVersion(manifest.Version) <= ParseVersion(currentVersion) ||
            manifest.PackageName != "LetMeInForever-" + manifest.Tag + ".zip" ||
            manifest.PackageSize <= 0 || manifest.PackageSize > MaxPackageBytes ||
            manifest.Sha256 == null || !Regex.IsMatch(manifest.Sha256, "^[a-f0-9]{64}$"))
            throw new InvalidDataException("Invalid or outdated update manifest.");
        return manifest;
    }

    private static byte[] Download(string address, long limit)
    {
        Uri uri = new Uri(address);
        for (int redirect = 0; redirect < 6; redirect++)
        {
            string host = uri.DnsSafeHost.ToLowerInvariant();
            if (uri.Scheme != "https" || !uri.IsDefaultPort || !String.IsNullOrEmpty(uri.UserInfo) ||
                !(host == "api.github.com" || host == "github.com" || host == "release-assets.githubusercontent.com" ||
                  host == "objects.githubusercontent.com" || host == "github-releases.githubusercontent.com"))
                throw new InvalidDataException("Untrusted update download location.");
            HttpWebRequest request = (HttpWebRequest)WebRequest.Create(uri);
            request.AllowAutoRedirect = false;
            request.Timeout = 20000;
            request.ReadWriteTimeout = 20000;
            request.UserAgent = "LetMeInForever-Updater";
            request.Accept = host == "api.github.com" ? "application/vnd.github+json" : "application/octet-stream";
            using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
            {
                int status = (int)response.StatusCode;
                if (status >= 300 && status < 400)
                {
                    uri = new Uri(uri, response.Headers["Location"]);
                    continue;
                }
                if (status != 200 || response.ContentLength > limit) throw new InvalidDataException("Invalid update response.");
                using (Stream input = response.GetResponseStream())
                using (MemoryStream output = new MemoryStream())
                {
                    byte[] buffer = new byte[65536];
                    int count;
                    DateTime deadline = DateTime.UtcNow.AddMinutes(3);
                    while ((count = input.Read(buffer, 0, buffer.Length)) != 0)
                    {
                        if (output.Length + count > limit || DateTime.UtcNow > deadline)
                            throw new InvalidDataException("Update download limit exceeded.");
                        output.Write(buffer, 0, count);
                    }
                    return output.ToArray();
                }
            }
        }
        throw new InvalidDataException("Too many update redirects.");
    }

    private static string AssetUrl(string tag, string name)
    {
        return "https://github.com/" + Repository + "/releases/download/" + Uri.EscapeDataString(tag) + "/" + Uri.EscapeDataString(name);
    }

    public static Task<LmifUpdate> CheckAsync(string currentVersion, string publicKey)
    {
        return Task.Run(delegate {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            byte[] releaseBytes = Download("https://api.github.com/repos/" + Repository + "/releases/latest", 1024 * 1024);
            Dictionary<string, object> release = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(Encoding.UTF8.GetString(releaseBytes));
            if ((bool)release["draft"] || (bool)release["prerelease"]) return null;
            string tag = (string)release["tag_name"];
            if (ParseVersion(tag) <= ParseVersion(currentVersion)) return null;
            byte[] manifestBytes = Download(AssetUrl(tag, "update.json"), 65536);
            byte[] signature = Download(AssetUrl(tag, "update.sig"), 1024);
            LmifManifest manifest = VerifyManifest(manifestBytes, signature, publicKey, currentVersion);
            if (manifest.Tag != tag) throw new InvalidDataException("Release version mismatch.");
            return new LmifUpdate { Manifest = manifest, ManifestBytes = manifestBytes, Signature = signature };
        });
    }

    public static string ValidateStage(string appRoot, string stage)
    {
        string root = Path.GetFullPath(appRoot).TrimEnd(Path.DirectorySeparatorChar);
        string updates = Path.Combine(root, ".updates");
        string full = Path.GetFullPath(stage).TrimEnd(Path.DirectorySeparatorChar);
        if (!String.Equals(Path.GetDirectoryName(full), updates, StringComparison.OrdinalIgnoreCase) ||
            !Regex.IsMatch(Path.GetFileName(full), "^[a-f0-9]{32}$")) throw new InvalidDataException("Invalid update staging directory.");
        foreach (string path in new string[] { root, updates, full })
            if (Directory.Exists(path) && (File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
                throw new InvalidDataException("Linked update directories are not supported.");
        return full;
    }

    public static Task<string> PrepareAsync(LmifUpdate update, string currentVersion, string publicKey, string appRoot)
    {
        return Task.Run(delegate {
            LmifManifest manifest = VerifyManifest(update.ManifestBytes, update.Signature, publicKey, currentVersion);
            string stage = Path.Combine(appRoot, ".updates", Guid.NewGuid().ToString("N"));
            ValidateStage(appRoot, stage);
            Directory.CreateDirectory(stage);
            File.WriteAllBytes(Path.Combine(stage, "update.json"), update.ManifestBytes);
            File.WriteAllBytes(Path.Combine(stage, "update.sig"), update.Signature);
            File.WriteAllText(Path.Combine(stage, "trusted-key.xml"), publicKey, new UTF8Encoding(false));
            // The worker and verifier come from the running installation, never from the unverified ZIP.
            foreach (string file in new string[] { "UpdateClient.cs", "UpdateWorker.ps1" })
                File.Copy(Path.Combine(appRoot, "src", file), Path.Combine(stage, file));
            byte[] zip = Download(AssetUrl(manifest.Tag, manifest.PackageName), manifest.PackageSize);
            string package = Path.Combine(stage, "package.zip");
            File.WriteAllBytes(package, zip);
            VerifyAndExtract(stage, publicKey, currentVersion);
            return stage;
        });
    }

    private static bool AllowedFile(string relative)
    {
        foreach (string required in Required) if (relative == required) return true;
        return Regex.IsMatch(relative, @"^(src/assets|docs/screenshots)/[a-zA-Z0-9_-]+\.png$");
    }

    public static string VerifyAndExtract(string stage, string publicKey, string currentVersion)
    {
        LmifManifest manifest = VerifyManifest(File.ReadAllBytes(Path.Combine(stage, "update.json")),
            File.ReadAllBytes(Path.Combine(stage, "update.sig")), publicKey, currentVersion);
        string zipPath = Path.Combine(stage, "package.zip");
        string payload = Path.Combine(stage, "payload");
        // Reverify even if preparation already extracted it. A new directory avoids trusting stale payload files.
        string extract = payload + "-" + Guid.NewGuid().ToString("N");
        Directory.CreateDirectory(extract);
        HashSet<string> found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long total = 0;
        string prefix = "LetMeInForever-" + manifest.Tag + "/";
        // Hold a read-only handle across hashing and extraction so verified bytes cannot change between them.
        using (FileStream package = new FileStream(zipPath, FileMode.Open, FileAccess.Read, FileShare.Read))
        {
            if (package.Length != manifest.PackageSize) throw new CryptographicException("Update package size verification failed.");
            string hash;
            using (SHA256 sha = SHA256.Create()) hash = BitConverter.ToString(sha.ComputeHash(package)).Replace("-", "").ToLowerInvariant();
            if (hash != manifest.Sha256)
                throw new CryptographicException("Update package verification failed.");
            package.Position = 0;
            using (ZipArchive archive = new ZipArchive(package, ZipArchiveMode.Read))
            {
                if (archive.Entries.Count > 512) throw new InvalidDataException("Too many update files.");
                foreach (ZipArchiveEntry entry in archive.Entries)
                {
                    string name = entry.FullName.Replace('\\', '/');
                    if (!name.StartsWith(prefix, StringComparison.Ordinal) || name.Contains("..") || name.Contains(":"))
                        throw new InvalidDataException("Unsafe archive path.");
                    string relative = name.Substring(prefix.Length);
                    if (relative.Length == 0 || name.EndsWith("/", StringComparison.Ordinal)) continue;
                    if (!AllowedFile(relative) || !found.Add(relative) || ((entry.ExternalAttributes >> 16) & 0xF000) == 0xA000)
                        throw new InvalidDataException("Unexpected update file.");
                    total += entry.Length;
                    if (entry.Length > 20 * 1024 * 1024 || total > 200 * 1024 * 1024)
                        throw new InvalidDataException("Update extraction limit exceeded.");
                    string destination = Path.GetFullPath(Path.Combine(extract, relative.Replace('/', Path.DirectorySeparatorChar)));
                    if (!destination.StartsWith(extract + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                        throw new InvalidDataException("Archive path escapes staging directory.");
                    Directory.CreateDirectory(Path.GetDirectoryName(destination));
                    using (Stream input = entry.Open())
                    using (Stream output = new FileStream(destination, FileMode.CreateNew))
                    {
                        byte[] buffer = new byte[65536]; int count; long written = 0;
                        while ((count = input.Read(buffer, 0, buffer.Length)) != 0)
                        {
                            written += count;
                            if (written > entry.Length) throw new InvalidDataException("Invalid archive length.");
                            output.Write(buffer, 0, count);
                        }
                        if (written != entry.Length) throw new InvalidDataException("Truncated update file.");
                    }
                }
            }
        }
        foreach (string required in Required) if (!found.Contains(required)) throw new InvalidDataException("Required update file missing.");
        if (ParseVersion(File.ReadAllText(Path.Combine(extract, "src", "version.txt")).Trim()) != ParseVersion(manifest.Version))
            throw new InvalidDataException("Packaged version mismatch.");
        return extract;
    }

    public static Mutex AcquireInstance(string appRoot)
    {
        string identity;
        using (SHA256 sha = SHA256.Create()) identity = BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(Path.GetFullPath(appRoot).TrimEnd('\\').ToUpperInvariant()))).Replace("-", "");
        Mutex mutex = new Mutex(false, "Local\\LetMeInForever-" + identity);
        bool acquired;
        try { acquired = mutex.WaitOne(0); } catch (AbandonedMutexException) { acquired = true; }
        if (!acquired) { mutex.Dispose(); throw new InvalidOperationException("Another app instance or update is already running."); }
        return mutex;
    }

    public static string QuoteArgument(string value)
    {
        StringBuilder quoted = new StringBuilder("\"");
        int slashes = 0;
        foreach (char c in value)
        {
            if (c == '\\') { slashes++; continue; }
            quoted.Append('\\', c == '"' ? slashes * 2 + 1 : slashes);
            slashes = 0; quoted.Append(c);
        }
        quoted.Append('\\', slashes * 2); quoted.Append('"');
        return quoted.ToString();
    }

    public static LmifInstallResult Install(string appRoot, string stage, string publicKey, string currentVersion)
    {
        stage = ValidateStage(appRoot, stage);
        string extract = VerifyAndExtract(stage, publicKey, currentVersion);
        string backup = Path.Combine(stage, "backup");
        if (Directory.Exists(backup)) throw new InvalidDataException("Update transaction already used.");
        Directory.CreateDirectory(backup);
        List<string> backedUp = new List<string>(), installed = new List<string>();
        try
        {
            foreach (string name in Managed)
            {
                string target = Path.Combine(appRoot, name);
                if (Directory.Exists(target) || File.Exists(target))
                {
                    if ((File.GetAttributes(target) & FileAttributes.ReparsePoint) != 0) throw new InvalidDataException("Linked app files are not supported.");
                    Move(target, Path.Combine(backup, name)); backedUp.Add(name);
                }
                Move(Path.Combine(extract, name), target); installed.Add(name);
            }
            return new LmifInstallResult { Success = true };
        }
        catch
        {
            bool restored = true;
            for (int i = installed.Count - 1; i >= 0; i--)
            {
                try { Move(Path.Combine(appRoot, installed[i]), Path.Combine(extract, installed[i])); }
                catch { restored = false; }
            }
            for (int i = backedUp.Count - 1; i >= 0; i--)
            {
                try { Move(Path.Combine(backup, backedUp[i]), Path.Combine(appRoot, backedUp[i])); }
                catch { restored = false; }
            }
            return new LmifInstallResult { Success = false, RolledBack = restored };
        }
    }

    private static void Move(string source, string destination)
    {
        if (Directory.Exists(source)) Directory.Move(source, destination);
        else File.Move(source, destination);
    }
}
