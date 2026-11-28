# Let Me In Forever

## [Download latest release](https://github.com/Cultti/let-me-in-forever/releases/latest)

Download **LetMeInForever-&lt;version&gt;.zip** under **Assets**, extract it, then double-click **Start Let Me In Forever.cmd**. This link always opens the latest published release.

A free, open source Windows app that automates World of Warcraft character creation attempts, including retries when a faction is temporarily unavailable because of population imbalance. It recognizes visible game UI, selects the configured ruleset and faction, enters the configured names, and retries creation. It can recover from recognized disconnect screens and stops for review when the roster or in-game UI appears after creation. It cannot confirm that a specific character was successfully created on the server.

## Open Horde character creation

Trying to open Horde character creation when faction balance restrictions keep it locked? Let Me In Forever retries the game's normal creation flow while you wait for a Horde slot to become available. It also supports Alliance, PvP and RP PvP. It cannot unlock a faction, bypass population restrictions or guarantee a character slot. The same ban risk applies to every retry.

## Ban risk and reliability

**This app automates game input and is against the game's Terms of Service. Using it may get your account suspended or permanently banned. You use it entirely at your own risk.** Blizzard prohibits unauthorized automation in its [End User License Agreement](https://www.blizzard.com/en-us/legal/08b946df-660a-40e4-a072-1fbde65173b1/blizzard-end-user-license-agreement). There is no claim that this app is undetectable or safe from enforcement.

**This app was created with AI. It may break at any time**, misidentify a screen, or perform an unintended action. Game updates, different clients, UI scales and fonts can break detection. Review the source and supervise every run. No warranty or support guarantee is provided.

## Transparency and cost

The project is open source so you can inspect what it does, including screen capture, input delivery, local settings and diagnostics. Source availability does not guarantee correctness or safety.

Other paid applications are available. We do not recommend opaque paid tools that do not expose what they do. This project is provided **free of charge**: we do not charge for downloads, accept payments or collect money for this app. It has no telemetry, automatic diagnostic uploads, subscription or payment flow. It checks GitHub for updates after startup; see the update section below for network details. The MIT license permits third parties to redistribute or sell copies; our free-of-charge policy describes this project's own distribution.

## Screenshots

The app UI below uses fictional example names; no game or account data is shown.

![Let Me In Forever, Alliance configuration](docs/screenshots/alliance.png)

![Let Me In Forever, Horde configuration](docs/screenshots/horde.png)

## Download and requirements

Open the [latest release](https://github.com/Cultti/let-me-in-forever/releases/latest) and download the attached `LetMeInForever-<version>.zip` under **Assets**. Extract the entire ZIP before starting the app. The attached app ZIP includes the README, license and screenshots.

Requires Windows with Windows PowerShell 5.1, .NET Framework, and an interactive desktop. No installer or additional PowerShell modules are needed. Keep the root launcher and the entire `src` folder together; `src` contains the app scripts and `src/assets` contains the detection images. Run from a folder you can write to. Administrator privileges are not required.

## How to use

1. Read the ban-risk warning above. Close any previous app instance.
2. Double-click **Start Let Me In Forever.cmd** in the extracted folder. Read the startup warning and click **Yes** to accept the ban risk and open the app. **No** (the default) exits. You must accept on every launch; acceptance is not saved.
3. Choose **PvP** or **RP PvP**, then **Alliance** or **Horde**.
4. Enter the character's **Main name** and **Secondary name**. The game enforces its own naming rules and availability.
5. Set **Min** and **Max** retry wait times in seconds (default 5-15). Allowed values are 0.1-3600; equal values give a fixed wait.
6. Open one `Wow.exe` window. Click **Start**, then focus WoW and keep it visible. Losing focus or minimizing the game pauses inspection and input.
7. Supervise the run. Press **F8**, click **Stop**, or close the app to stop. Stop before changing settings.

The app navigates recognized ruleset, race and appearance screens, fills names, acknowledges recognized faction-unavailable messages, and retries Finish. Disconnects trigger recovery through the configured creation steps. Unknown screens and modal dialogs pause input; a loading/unknown state lasting 60 seconds stops the run with a technical report. After Finish, repeated roster or in-game observations stop the run for your review. The app does not log out existing characters or verify the created character's identity.

Clicks, text and Enter use window messages. Some clients ignore them; a successful Windows call does not prove that the game accepted the input. Recognition requires compatible UI artwork and layout. There is no universal client support.

## Automatic updates

Version 20 and newer check the latest published GitHub release after you accept the startup warning. If a newer, verified release is available, the app offers **Update to <version> and restart**. You can also click **Check for updates** to retry a check. Failed checks do not stop normal app use; you can still download the latest ZIP manually.

Clicking Update stops game automation, downloads and verifies the package in the background, closes the app, installs the new files, and reopens it. Saved `settings.json` and `diagnostics/` are preserved. The restarted app asks you to accept the ban-risk warning again and stays stopped; it does not resume game input automatically. Only one app instance per installation may run at a time, including during installation.

**Update verification is separate from Windows code signing.** Releases include `update.json` and `update.sig`. The app verifies the exact manifest bytes with a pinned RSA-3072 public key and SHA-256, then checks the ZIP's signed size and hash. Versions must increase. The helper comes from the installed app, rechecks the signature and ZIP after the parent exits, rejects unexpected or unsafe archive paths, and installs only the managed app files. It never accepts a verification failure or falls back to an unsigned update. This does not remove Windows security warnings.

If file replacement fails, the updater attempts to restore the previous files. Staging files and backups remain under local `.updates/` for recovery; they are excluded from Git, release ZIPs and diagnostic exports. A power failure, disk failure or failed rollback may require extracting a fresh release ZIP manually. Keep your root-level settings and diagnostics when recovering. This mechanism trusts the initial manually downloaded app and its pinned key; it cannot protect a compromised local machine, release-signing key or signing workflow, or guarantee that a signed release is bug-free.

Update checks contact GitHub's public release API and download hosts. GitHub receives normal connection data such as your IP address and the generic app User-Agent. No character names, settings, screenshots, diagnostics or installation identifier are included in those requests. Downloads and installation happen only after you click Update. Older versions (v19 and earlier) need one manual upgrade to v20 or newer to gain this feature.

## Privacy and diagnostics

Configured character names remain in **local `settings.json`** so they can be restored next time. Never upload that file. Delete it to reset saved settings.

Starting a run creates a new local `diagnostics/debug-<random-id>` directory. When the app encounters an unknown screen, it automatically saves the exact game client frame as `screen.png`. A loading/unknown timeout also saves the latest available client frame. **Export ZIP includes these screenshots by default**, together with the technical logs and report metadata. Repeated identical unknown frames are suppressed; a new encounter can create another report. Capture is limited to the focused, visible WoW client area, not the entire desktop.

Screenshots may show character names, account information, chat or other private game content. Review the ZIP before posting it publicly and redact sensitive image content if necessary. Nothing is uploaded automatically. **Open diagnostics** opens the local folder.

Text logs and metadata contain technical debug data: elapsed milliseconds, screen classifications, template-match measurements, frame dimensions, workflow decisions, input coordinates and retry counts. They do not record configured character names, account details, process IDs, window handles, absolute paths, machine/user names, exception traces, wall-clock timestamps or timezone information. Diagnostic settings copies are not created. The screenshots themselves are unredacted and are not covered by these text-log protections.

Older reports from v16 and earlier also included private settings and other identifying details in their text files. Updating does not sanitize existing reports. Local settings, diagnostics, private game captures and old release ZIPs are excluded from Git and app release packages.

## Report an issue

Open the repository's **Issues** tab, choose **New issue > Bug report**, and add a short description and your debug ZIP.

Describe the problem and attach a debug ZIP: click **Stop**, then **Export ZIP**. Explorer opens with the ZIP selected; drag it into your issue. Client screenshots are included automatically. Review all files and screenshots for private information before sharing, and never attach `settings.json` or credentials. Public issues are visible to everyone. There is no guarantee that a report will be fixed.

## Folder layout

```text
Start Let Me In Forever.cmd   Launch the app from here
src/                         App, detector, updater, public key and version
  assets/                    Game UI reference images
tests/                       Offline regression checks
scripts/                     Release build script
docs/screenshots/            README screenshots
.github/                     Release workflow and issue template
README.md
LICENSE
```

The downloaded app ZIP keeps the same launcher, `src`, and `docs` layout, with the README and license at its root. Tests and build scripts are not included in app ZIPs. Saved `settings.json` and `diagnostics/` stay beside the root launcher, so existing local settings and reports continue to work. Local fixtures belong in the ignored `tests/fixtures/local/` directory; generated ZIPs belong in ignored `dist/` (historical local bundles are in `dist/legacy/`).

## Development and releases

Run offline checks from Windows PowerShell without starting game automation:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-StartupConsent.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-Configuration.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-ObservationTiming.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-Updates.ps1
```

Other `tests/Test-*.ps1` scripts accept local screenshot/report fixtures for detector regressions. Keep private fixtures outside Git. Configuration checks verify profile selection, persistence, report deduplication, export and privacy rules.

Build a release ZIP locally:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Build-Release.ps1 -Version v20
```

The build uses an explicit allowlist, excluding local settings, diagnostics, private fixtures and historical ZIPs. Output goes into `dist`. For a rebuild, remove the corresponding `release-stage/LetMeInForever-<version>` directory first.

On GitHub, publish a Release using a version tag such as `v20` or `v20.0.1`. First update `src/version.txt` to match the stable version tag. The **Package release** GitHub Actions workflow checks the app, builds the ZIP from that tag, signs its update manifest and uploads the ZIP, `update.json` and `update.sig` to the same Release. Enable Actions and permit the workflow's `contents: write` permission. The workflow runs after publication, so the asset appears once the job finishes.

### Release signing key

The app's pinned public key is `src/update-public-key.xml`. The private key is stored as the GitHub Actions secret `UPDATE_SIGNING_KEY_XML`; it is never committed, included in app ZIPs or distributed to users. The signing step verifies that the secret matches the pinned public key and fails if it is missing or incorrect. Local ZIP builds do not need the private key and are not automatically trusted update packages.

Keep the existing key across releases. Do not regenerate it for each version. Restrict access to the repository, release workflow and Actions secrets. Losing the private key without a compatible key-rotation release requires users to manually download a new trusted app. The test suite generates disposable test keys in memory; it does not use the production signing secret.

## License and third-party material

Project source code is licensed under the [MIT License](LICENSE). World of Warcraft and Blizzard marks and game UI artwork belong to their respective owners. Cropped UI reference images in `src/assets` are third-party game material and are not relicensed by this project's MIT license. No affiliation with or endorsement by Blizzard is claimed.
