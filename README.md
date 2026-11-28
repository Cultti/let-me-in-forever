# Let Me In Forever

A free, open source Windows app that automates World of Warcraft character creation attempts, including retries when a faction is temporarily unavailable because of population imbalance. It recognizes visible game UI, selects the configured ruleset and faction, enters the configured names, and retries creation. It can recover from recognized disconnect screens and stops for review when the roster or in-game UI appears after creation. It cannot confirm that a specific character was successfully created on the server.

## Open Horde character creation

Trying to open Horde character creation when faction balance restrictions keep it locked? Let Me In Forever retries the game's normal creation flow while you wait for a Horde slot to become available. It also supports Alliance, PvP and RP PvP. It cannot unlock a faction, bypass population restrictions or guarantee a character slot. The same ban risk applies to every retry.

## Ban risk and reliability

**This app automates game input and is against the game's Terms of Service. Using it may get your account suspended or permanently banned. You use it entirely at your own risk.** Blizzard prohibits unauthorized automation in its [End User License Agreement](https://www.blizzard.com/en-us/legal/08b946df-660a-40e4-a072-1fbde65173b1/blizzard-end-user-license-agreement). There is no claim that this app is undetectable or safe from enforcement.

**This app was created with AI. It may break at any time**, misidentify a screen, or perform an unintended action. Game updates, different clients, UI scales and fonts can break detection. Review the source and supervise every run. No warranty or support guarantee is provided.

## Transparency and cost

The project is open source so you can inspect what it does, including screen capture, input delivery, local settings and diagnostics. Source availability does not guarantee correctness or safety.

Other paid applications are available. We do not recommend opaque paid tools that do not expose what they do. This project is provided **free of charge**: we do not charge for downloads, accept payments or collect money for this app. It has no telemetry, automatic diagnostic uploads, subscription or payment flow. The MIT license permits third parties to redistribute or sell copies; our free-of-charge policy describes this project's own distribution.

## Screenshots

The app UI below uses fictional example names; no game or account data is shown.

![Let Me In Forever, Alliance configuration](docs/screenshots/alliance.png)

![Let Me In Forever, Horde configuration](docs/screenshots/horde.png)

## Download and requirements

Open this repository's **Releases** page and download the attached `LetMeInForever-<version>.zip` under **Assets**. Extract the entire ZIP before starting the app. The attached app ZIP includes the README, license and screenshots.

Requires Windows with Windows PowerShell 5.1, .NET Framework, and an interactive desktop. No installer or additional PowerShell modules are needed. Keep the launcher, `LetMeInForever.ps1`, `WowDetection.cs`, and `assets` folder together. Run from a folder you can write to. Administrator privileges are not required.

## How to use

1. Read the ban-risk warning above. Close any previous app instance.
2. Double-click **Start Let Me In Forever.cmd** in the extracted folder.
3. Choose **PvP** or **RP PvP**, then **Alliance** or **Horde**.
4. Enter the character's **Main name** and **Secondary name**. The game enforces its own naming rules and availability.
5. Set **Min** and **Max** retry wait times in seconds (default 5-15). Allowed values are 0.1-3600; equal values give a fixed wait.
6. Open one `Wow.exe` window. Click **Start**, then focus WoW and keep it visible. Losing focus or minimizing the game pauses inspection and input.
7. Supervise the run. Press **F8**, click **Stop**, or close the app to stop. Stop before changing settings.

The app navigates recognized ruleset, race and appearance screens, fills names, acknowledges recognized faction-unavailable messages, and retries Finish. Disconnects trigger recovery through the configured creation steps. Unknown screens and modal dialogs pause input; a loading/unknown state lasting 60 seconds stops the run with a technical report. After Finish, repeated roster or in-game observations stop the run for your review. The app does not log out existing characters or verify the created character's identity.

Clicks, text and Enter use window messages. Some clients ignore them; a successful Windows call does not prove that the game accepted the input. Recognition requires compatible UI artwork and layout. There is no universal client support.

## Privacy and diagnostics

Configured character names remain in **local `settings.json`** so they can be restored next time. Never upload that file. Delete it to reset saved settings.

Starting a run creates a new local `diagnostics/debug-<random-id>` directory. Version 17 and newer save technical debug data only: elapsed milliseconds, screen classifications, template-match measurements, frame dimensions, workflow decisions, input coordinates and retry counts. They do **not** save character names, account details, raw game screenshots, process IDs, window handles, absolute paths, machine/user names, exception traces, wall-clock timestamps or timezone information. Diagnostic settings copies are not created. Frames are analyzed in memory and are not written to diagnostic files.

Nothing is sent automatically. **Export ZIP** packages the current run's technical report for manual sharing. **Open diagnostics** opens the local folder. Review the export before attaching it to a public issue. Technical measurements still describe your setup and activity; this is data minimization, not a promise of anonymity.

**Older releases (v16 and earlier) saved character names, raw screenshots and other identifying details.** Updating does not sanitize existing files. Do not share old reports or old release ZIPs. Delete old diagnostics yourself if you no longer need them. They are excluded from Git and release builds.

## Report an issue

Open the repository's **Issues** tab, choose **New issue > Bug report**, and complete the template. Include app version, Windows version, game client build, resolution/UI scale, expected behavior, actual behavior and reproduction steps. Avoid account, character and realm names.

If useful, reproduce in v17 or newer, click **Stop**, then **Export ZIP**. Review every file and attach only that new technical report. Never attach `settings.json`, game screenshots, old diagnostic ZIPs, credentials, email addresses, device names, IP addresses or local file paths. Public issues are visible to everyone. There is no guarantee that a report will be fixed.

## Development and releases

Run offline checks from Windows PowerShell without starting game automation:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Test-Configuration.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Test-ObservationTiming.ps1
```

Other `Test-*.ps1` scripts accept local screenshot/report fixtures for detector regressions. Keep private fixtures outside Git. Configuration checks verify profile selection, persistence, report deduplication, export and privacy rules.

Build a release ZIP locally:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Build-Release.ps1 -Version v17
```

The build uses an explicit allowlist, excluding local settings, diagnostics, private fixtures and historical ZIPs. Output goes into `dist`. For a rebuild, remove the corresponding `release-stage/LetMeInForever-<version>` directory first.

On GitHub, publish a Release using a version tag such as `v17` or `v17.0.1`. The **Package release** GitHub Actions workflow checks the app, builds the ZIP from that tag and uploads it to the same Release. Enable Actions and permit the workflow's `contents: write` permission. The workflow runs after publication, so the asset appears once the job finishes.

## License and third-party material

Project source code is licensed under the [MIT License](LICENSE). World of Warcraft and Blizzard marks and game UI artwork belong to their respective owners. Cropped UI reference images in `assets` are third-party game material and are not relicensed by this project's MIT license. No affiliation with or endorsement by Blizzard is claimed.
