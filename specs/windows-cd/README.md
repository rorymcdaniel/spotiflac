# SpotiFLAC CD 5.6.0 for Windows — implementation specification

**Start here.** Prepared 25 December 2026 for Rory’s fork. This is a handoff for a future implementation task. The current product is 5.2.7. No 5.6.0 CD edition has been built.

When Rory asks you to implement this spec, own the work through a verified, downloadable Windows x64 installer. Read this file, then `PHASE-1.md` for provider evidence and `VERIFICATION.md` for the release criteria. All three live in `specs/windows-cd/`. The spec supersedes the older report’s plan to stay on 5.2.7. Carry the three files into the implementation branch. The original handoff is a local documentation commit on `windows-cd-installer`.

## 1. What Rory wants

Rory develops on a Mac and installs on a Windows 11 x64 PC. A previous portable package put one ZIP inside another. Windows showed SmartScreen and then could not find `connectivity_plus_plugin.dll` when the executable ran without its dependencies. The replacement installer works. Keep that simplicity.

A new user should run one setup EXE, choose **Recommended setup**, find an album by name or Spotify link, and see which tracks are available locally or from a connected, authorized source. They should be able to save authorized audio locally and burn an album or a custom mixtape for a conventional CD player. Nobody should have to find a registry URL, extract an archive, download DLLs, manually order extensions or install Flutter, Rust or FFmpeg. A user who skips online setup can still play local files and make discs.

**Release target** — SpotiFLAC CD 5.6.0, Windows x64. Keep the existing macOS CD path functional when porting shared code. ARM64, mobile builds, a new public release channel, paid signing and a new music service are outside this delivery unless separately requested. Do not let an optional platform block the x64 installer.

**Decisions proposed by this spec** — Use the pinned Mornye release as the foundation. Offer Spotify Web for discovery and Jellyfin as an optional original-file source for a user who has a server. Keep the ordinary extension picker for other compatible sources. Neither an account nor a server has been supplied. Do not assume Rory has Jellyfin. Treat these as recommended product choices, not a claim of prior approval for specific services. If the implementation request specifies different providers, preserve the same verification and consent requirements.

## 2. Establish the baseline before editing

| Item | Evidence or location |
|---|---|
| Working directory and repository | `/Users/rory/Code/spotiflac` · `rorymcdaniel/spotiflac` · public GitHub fork |
| Original 5.2.7+166 base | `db1e3ff6e34247515829453eada2d22d41c7b3b0` |
| CD implementation on `main` | `176a735db914ec5438109a07f3e08ac38ffc87d8` |
| **Full working baseline** | `windows-cd-installer` at `1e4711c838f431b7243a439a97ca8c6e6801c32f`. Includes packaging, docs and Windows install tests from `4cfba79`, `98731b0` and `1e4711c`. Starting at `main` alone loses those changes. |
| Target source | `mornyeapp/Mornye` tag `v5.6.0`, peeled commit `fc3503a6bb840b60b73df3234f2052652e5660f4`, version `5.6.0+184` |
| Reviewed JavaScript catalog | `mornyeapp/Mornye-Extension` revision `8070d641823881d863079b107b4b21914ec2c723`, `registry.json`. Package IDs, versions and SHA-256 values are in `PHASE-1.md`. |
| Known-good installer | `/Users/rory/Downloads/SpotiFLAC-CD-v5.2.7-windows-x64-setup.exe` · SHA-256 `6a1cd1012eebcb96390b8fb9364a0b0ad8dcbfd1b701818ff3864e9039bcb914` |

The [source release](https://github.com/mornyeapp/Mornye/releases/tag/v5.6.0) `https://github.com/mornyeapp/Mornye/releases/tag/v5.6.0` attaches mobile assets. Stock Windows builds are published in the separate [desktop release](https://github.com/mornyeapp/Mornye-Desktop/releases/tag/v5.6.0) `https://github.com/mornyeapp/Mornye-Desktop/releases/tag/v5.6.0`. They lack Rory’s CD changes. Build this fork from source. The original `spotiflac-app/spotiflac` was still at 5.2.7 on the research date.

Run these inspections in the original checkout. Check the date, remote refs, current work, available space, Actions access and any newer local changes. Only about 2.5 GiB was free on the Mac during handoff. Prefer hosted Windows builds and avoid deleting user files.

```sh
git status --short --branch --untracked-files=all
git remote -v
git log -6 --oneline --decorate
git diff --stat db1e3ff 1e4711c
git show 176a735 -- lib/providers/playback_provider.dart lib/screens lib/widgets/desktop
git diff 176a735 1e4711c -- .github/workflows/desktop.yml windows/installer scripts
gh repo view rorymcdaniel/spotiflac --json defaultBranchRef,viewerPermission,visibility
df -h .
```

**Exit condition** — Locate the full baseline and verified fallback installer, protect any later edits and record the exact source and extension revisions. If the named branch has moved, account for the additional commits. Resolve differences before overwriting a file. The owning checkout and fallback must remain usable.

## 3. Bring the fork forward

Use a separate integration branch and preferably a worktree. Treat Mornye and this independently initialized fork as separate histories. Check their ancestry locally. Prefer importing the pinned source tree as an isolated, reviewable change on a branch descended from the working CD baseline, then port the fork-specific changes as small commits. Keep provenance, licenses and notices. Review imported workflows before the first push, particularly release publishing, distribution credentials, notifications and self-updates. Never force-push either existing branch.

The following is a starting sequence for a fresh worktree on this Mac once implementation is authorized. Inspect existing refs and worktrees first. Reuse an existing integration branch when resuming. The fetch targets a private local ref to avoid tag collisions.

```sh
git worktree list
git fetch --no-tags https://github.com/mornyeapp/Mornye.git refs/tags/v5.6.0:refs/upstream/mornye/v5.6.0
git rev-parse 'refs/upstream/mornye/v5.6.0^{commit}'
git merge-base --is-ancestor 1e4711c838f431b7243a439a97ca8c6e6801c32f windows-cd-installer
git worktree add -b cd/mornye-5.6.0 ../spotiflac-cd-560 windows-cd-installer
```

Compare the printed SHA to the target before importing. Keep the fork's build and product changes separated from unrelated upstream changes. Do not infer compatibility by changing version strings or weakening the host's runtime checks. Mornye adds actual functionality such as `deferredPreview@1`. Preserve upstream internal Dart package `mornye`, Rust crate names and native ABI where possible. Adapt fork imports, product identity and packaging at the boundaries.

| Work area | Where to start and what to carry forward |
|---|---|
| CD engine | Port `lib/services/audio_cd_burner.dart`, `lib/widgets/audio_cd_dialog.dart`, `windows/runner/audio_cd.cpp`, both Windows CMake files and the CD localization entries. Adapt the desktop FFmpeg runner and file-access API. Keep the native helper a separate executable. |
| Entry points | Compare the album, downloaded album, local album, queue and desktop track menu changes from `176a735`. The old `spotiflac_library_screen.dart` maps to `lib/screens/mornye_library_screen.dart`. Follow actual split widgets and selection routes. Restore every reachable CD action on the desktop layouts. |
| Track resolution | Port `lib/providers/playback_provider.dart` behavior for ordered batch resolution. A CD preview must retain download history for missing or disconnected drives. Keep normal playback behavior and existing playlist tests. |
| Setup | Start with `lib/screens/setup_desktop.dart`, `setup_screen.dart`, `main_shell_startup_prompts.dart`, the empty Home state and Settings. Preserve Mornye’s restore-from-backup, language and directory steps. |
| Provider lifecycle | Reuse `lib/providers/repo_provider.dart`, `extension_provider.dart`, `extension_provider_priority.dart` and `extension_auto_update_provider.dart`. Mornye supports multiple ordered repositories, per-extension source pins and automatic update checks. The one-registry limitation in Phase 1 applies to 5.2.7. |
| Windows deployment | Adapt `windows/installer/mornye.iss`, `scripts/package_windows.ps1` and `scripts/check_windows_bundle.ps1` using the CD edition on `1e4711c`. Port `scripts/test_windows_cd_installer.ps1`. Inspect `windows/runner/main.cpp`, `Runner.rc`, `lib/constants/app_info.dart` and `lib/services/desktop_updater.dart` together. |

**Exit condition** — The new branch builds the actual 5.6.0 runtime, keeps the CD product identity, and loads the extension system and local library. Track every one of the 23 paths in the original diff as ported, adapted, superseded or deliberately excluded with a reason. Keep the old fork as a rollback reference.

## 4. Windows identity and migration

- Retain the CD edition’s Inno AppId `{A4CCBB4D-D941-4BD5-A405-B6D60AC8D428}`, display name **SpotiFLAC CD**, per-user folder `%LOCALAPPDATA%\Programs\SpotiFLAC CD`, Start Menu shortcut and desktop shortcut checked on first install. Respect a previous opt-out. Keep `spotiflac.exe` and `spotiflac_cd.exe` in that folder. Ensure the application, build scripts and shortcuts agree on names. Preserve the Mornye backend DLL name if its loader expects it.
- The old CD edition shares parts of regular SpotiFLAC’s profile, mutex, taskbar identity and `spotiflac://` link handling. Stock Mornye uses a separate identity and `mornye://`. Inspect actual version-resource names, folder APIs, preferences, databases, extension storage, secure key scope, URI registration and startup paths on Windows. Changing only the installer name can produce an apparently empty library.
- Give the new CD edition an isolated profile and matching window/shortcut identity. On a real CD upgrade, snapshot the old state before first write and migrate a copy once. With the old app closed, use consistent database snapshots including pending journal state. Keep legacy files usable for rollback. Detect other editions and ambiguous profiles. Ask in the app before importing an unrelated profile. Honor a restored backup and retain the original music files in place.
- Preserve tracks and paths, playlists, collections, history, preferences, selected folder, language, registry order, extension provenance, priorities and intentional disables. Preserve valid sessions through supported secure storage where possible. Where a key or account cannot migrate, keep its old store intact and offer reauthentication. Never export secrets as plain text. On error or interruption, recover cleanly and offer retry without duplicating records.
- Ensure browser callbacks reach the CD instance. Prefer a distinct supported scheme. For a required legacy handler, respect existing ownership and restore it on uninstall only when still owned by this app. Test running and cold-start callbacks. Keep stock updaters and remote release prompts from replacing the CD edition. Use a verified CD-only feed or disable app replacement and explain how to update. Extension updates remain separate.

**Exit condition** — Fresh install, upgrade, rerun, coexistence and rollback meet the Windows checks in `VERIFICATION.md`. A previous library remains accessible and an unrelated app retains its files.

## 5. One-click setup and repair

**Entry points.** Offer **Recommended setup**, **Customize** and **Use local files only** during desktop onboarding. Users who restored a profile or already finished onboarding can enter from empty Home or **Settings → Extensions → Set up providers**. Offer **Repair setup** there after setup. Do not repeat a dismissed prompt each launch. Use native desktop styling, keyboard navigation, readable progress and localized strings. Always leave a route to the library.

**Recommended setup.** Show source, provider names, requested access and any account needs in the same screen as the approval button. One click adds the reviewed catalog if absent, installs missing approved extensions, enables those newly requested, fills empty defaults and checks capabilities. No manual repository URL entry. Keep built-in lyrics. Offer the Windows Music folder and an existing-album folder picker. Respect existing output and scan locations. A user may scan a collection without copying it.

**Provider contract**

| Function | Expected behavior |
|---|---|
| Discovery | First candidate `spotify-web` 1.10.9. Confirm name search, artist, album, playlist, artwork, disc and track metadata, Spotify URL handling, Home and related tracks independently. Use as a default where missing. It supplies no audio. If unavailable, show the specific failed feature and a tested alternative or retry. |
| Download setup | Show available, authorized source choices with quality and sign-in requirements. Configure the selected compatible provider automatically, including an appropriate default and explicit fallback preferences. Support at least one real source through the complete save-to-library path. The proposed testable source is `jellyfin` 1.1.1 against a disposable server with original test audio. Present **Connect your server** only as an option. Keep downloads visibly unconfigured until a usable source is connected. |
| Quality | Prefer original lossless audio when available. Display the actual saved format and quality. Ask before a lossy fallback if lossless was selected. Preserve source files and track/disc order. Do not label a transcoded lossy recording as a lossless original. |
| Other services | Use Customize for additional reviewed, compatible options. Check account authorization, service availability, runtime requirements and actual behavior separately. Membership in the catalog alone does not establish download rights, functionality or trust. No bulk activation of all 14 packages. |
| Local use | Make imported albums and downloaded tracks accessible to both CD workflows. A network stream or metadata-only result needs a real local file before burning. Show which tracks are missing and how to locate them. |

**Trust and persistence.** Keep a small versioned preset of reviewed IDs, package versions, immutable upstream revisions, declared features and expected SHA-256 values. Consult `PHASE-1.md` before choosing or updating packages. Use the JavaScript registry. Resolve package filenames from the registry because some differ from the IDs. Mutable `main` package URLs inside an old catalog can drift. For automatic setup, obtain the matching revision’s package bytes over HTTPS, verify digest, identity, version, permissions, supported runtime and host compatibility **before execution**. Use the normal sandbox and serialized install APIs. Keep certificate checks intact. Never place credentials, developer keys, personal backups or user audio in the installer or logs.

A repository pin records which source owns an ID. It does not freeze package bytes. Ensure startup auto-update, restore and repair cannot silently bypass preset checks. Preserve user-managed sources, preferences and intentional disables. For managed packages surface reviewed updates, defer reload during active work, and retain the last working version on failure. Keep a custom source for a conflicting ID unless the user chooses to switch.

**Recovery.** Represent each component separately as ready, skipped, awaiting sign-in, unavailable, incompatible or failed with a remedy. Persist progress only after verification. Serialize repeated clicks and concurrent background updates. On interruption, keep successful components, clean incomplete staging and retry only missing or failed items. Repair must be safe on a healthy, customized profile. A network outage must never block local playback or burning.

**Exit condition** — A fresh Windows profile can set up discovery without typing a URL, connect an authorized source without hand-installing its package, save a real fixture and use it in a CD project. Repeating setup, restarting, repairing or declining online features preserves user choices.

## 6. Audio CD behavior to preserve

1. Open **Burn this album to CD** from the album view and library album More menu. Preserve album order, select one disc at a time on multi-disc releases and show missing files before writing.
2. Open **Create a mixtape CD** from Library or selected tracks’ context menu. Add local audio files, move tracks up/down and remove them. Preserve order and edits after a failed burn or a drive refresh.
3. Pick a recorder and require an explicit **Burn CD** action. Show preparation progress, writing, finalization and actionable errors. Prevent concurrent burns and premature success. Never erase media automatically.
4. Prepare all audio before touching the disc. Use bundled FFmpeg for 44,100 Hz, stereo, signed 16-bit PCM, 588 stereo frames per sector, 2,352 bytes per sector, 75 sectors per second. Pad short nonempty tracks to four seconds and align to sectors. Enforce 1–99 tracks, 80 minutes total and actual blank CD-R/RW capacity. Reject corrupt, empty, missing or unsplit virtual CUE tracks. Clean temporary files after success and failure. A full disc needs about 810 MiB of scratch space.
5. Preserve the Windows IMAPI2 helper and the macOS `drutil` path. Produce a finalized audio CD playable in a conventional player. Recorder enumeration without a drive is a valid empty result. A missing helper is an installation fault and needs a distinct error.

**Exit condition** — Both CD flows and the prepared audio pass the tests in `VERIFICATION.md`. Only an actual burn and playback establishes physical hardware success.

## 7. Finish the work

Follow `VERIFICATION.md` through artifact retrieval and checksum comparison. Keep a short implementation record with commits, provider decisions, baseline failures, verification evidence, known limitations and rollback steps. Include the next-upgrade procedure so future releases can repeat the source import, replay the focused CD changes, refresh package reviews and rerun the same gates.

A code diff, passing mock tests, stock Mornye download or a GitHub run still in progress is an incomplete handoff. Deliver the standalone installer, evidence and user instructions. If a required test is blocked, say precisely which capability remains unverified, preserve successful work and keep the working 5.2.7 fallback available.
