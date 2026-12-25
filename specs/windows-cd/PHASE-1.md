# SpotiFLAC CD for Windows — Provider setup review

25 December 2026 · Windows x64 · 5.2.7 build 166 · Research only

## Decision

**Approve a small, optional setup for search and library management. Keep lossless downloads as a separate decision.** Spotify Web 1.10.9 is the first package I would test. It covers name search, Spotify links, Home discovery, artwork and album details without asking for a personal Spotify login in its settings. It cannot supply an audio file. The CD burner works with local files today.

If the priority is searching for an album and immediately downloading lossless audio in the app, the proposed small setup will not deliver that by itself. Of 14 current packages, seven clear the declared version and runtime requirements. Four of those seven supply metadata only. The other three advertise AAC or Opus/M4A options. None of the three advertises lossless FLAC. A CD made from a lossy source retains that source’s limitations.

## Recommended experience

1. On first run or on the empty Home screen, offer **Set up search and library**, **Customize**, and **Keep using local files**. Show the provider, publisher and permissions before installing. Existing users can use the same action under Settings.
2. Use the reviewed JavaScript registry snapshot. Validate exact package identity, version, required features and SHA-256 before installation. Preserve a different configured repository, user choices, disabled providers and existing accounts. Leave updates available for review. A changed or unavailable package should leave the previous working setup intact.
3. Set Spotify Web as the search and metadata default only where missing. Keep existing lyrics and local audio. Offer a Music folder for scanning, a folder picker for previously acquired albums and clear status for search, Home, local files and downloads separately. Do not display “Downloads ready” based solely on a search result.
4. Keep a **Repair setup** action that identifies failed components and retries only those. The app must still open the library and burn a local mixtape offline. No account tokens or private backup data belong in the installer.

## Registry evaluation

The [SpotiFLAC guide](https://spotiflac.com/extension) `https://spotiflac.com/extension` points to Mornye and zarzet. I checked the raw endpoints. The zarzet and Mornye files had the same SHA-256 on the review date. The older spotiflacapp raw path returned HTTP 404. These legacy names do not provide an independent backup.

**Preferred source** — [Mornye JavaScript registry](https://github.com/mornyeapp/Mornye-Extension/blob/8070d641823881d863079b107b4b21914ec2c723/registry.json) `https://github.com/mornyeapp/Mornye-Extension/blob/8070d641823881d863079b107b4b21914ec2c723/registry.json`. It includes 14 packages with SHA-256 records. Its [provider source and build notes](https://github.com/mornyeapp/Mornye-Extension/tree/8070d641823881d863079b107b4b21914ec2c723) `https://github.com/mornyeapp/Mornye-Extension/tree/8070d641823881d863079b107b4b21914ec2c723` explain the separation of JavaScript and Python catalogs. Use the JavaScript catalog only. The app has one active registry. A preconfigured list can show selected packages without taking over the user's saved registry.

**Alternatives checked**

- [Akramx15 mirror](https://github.com/Akramx15/mornye-extensions/tree/635f6506702b3175cb7ad62ac942a7529e232b12) `https://github.com/Akramx15/mornye-extensions/tree/635f6506702b3175cb7ad62ac942a7529e232b12` contains older packages and two additions. Its Catalog Search source queries Deezer and iTunes, but the manifest lacks the searchBehavior.enabled flag used for the Home search picker. Lyrics Pro overlaps with built-in LRCLIB. I would skip this mirror.
- [KiwireZ registry](https://github.com/KiwireZ/SpotiFLAC-Extension/blob/56e52daf54ed605866539454be0c62fb4fc7ed29/registry.json) `https://github.com/KiwireZ/SpotiFLAC-Extension/blob/56e52daf54ed605866539454be0c62fb4fc7ed29/registry.json` lists eight older versions with download URLs under the legacy owner. A moving package URL can fall out of sync with those historical digests.
- [LOKI015 registry](https://github.com/LOKI015/SpotiFLAC-Extension/blob/ba561bedf9ba78a1cf2169a0749711d0362bd8be/registry.json) `https://github.com/LOKI015/SpotiFLAC-Extension/blob/ba561bedf9ba78a1cf2169a0749711d0362bd8be/registry.json` has older versions and lacks the SHA-256 field on all nine entries. I would exclude it from automatic setup.

## All 14 current packages

Minimum versions below use the registry listing. Spotify Web's packaged manifest says 4.2.3, below the registry minimum of 4.3.0. Both pass on 5.2.7. A missing sign-in field does not guarantee access, regional availability or a working service. A service session is distinct from a personal account.

| Package | Minimum app | Recommendation and account considerations |
|---|---|---|
| Spotify Web 1.10.9 | 4.3.0 | **Test as default.** No personal sign-in field. Search, album and disc metadata, artwork, Spotify links, Home and related tracks. No audio. |
| Amazon Music 2.3.26 | 5.6.0 | Hold. Newer host required. Uses a signed service session. A custom endpoint can require a key. |
| Apple Music 1.5.11 | 5.6.0 | Hold. Newer host required. The package includes a media user token setting. |
| SoundCloud 1.0.16 | 4.9.1 | Optional only. No login field. AAC up to 160 kbps. No Home feed declared. |
| YouTube Music 2.4.10 | 4.5.1 | Optional only. No mandatory personal sign-in field. Opus/M4A with optional token configuration. Home country defaults to Indonesia. |
| Deezer 1.3.15 | 5.6.0 | Hold. Newer host and service session required. |
| Qobuz 1.2.33 | 5.6.0 | Hold. Also needs deferredPreview@1, absent in this fork. Optional custom server settings. |
| Tidal 1.2.25 | 5.6.0 | Hold. Requires newer host and signed service support. |
| Bugs Music 2.0.7 | 3.0.1 | Optional Korean catalog. Search and Home, no login field or audio. |
| Melon Music 2.0.7 | 3.0.1 | Optional Korean catalog. Search and Home, no login field or audio. |
| Genie Music 2.0.7 | 3.0.1 | Optional Korean catalog. Search and Home, no login field or audio. |
| JioSaavn 1.0.10 | 4.9.5 | Optional only. No login field. AAC up to 320 kbps, search and Home. |
| Beatport 1.0.4 | 5.6.0 | Hold. Newer host and signed service required. |
| Jellyfin 1.1.1 | 5.3.0 | Best candidate for a personal server after compatibility work. Server URL, username and password or API key. Original-file option, search, Home and lyrics. |

Evidence comes from the versioned [manifests and source](https://github.com/mornyeapp/Mornye-Extension/tree/8070d641823881d863079b107b4b21914ec2c723/sources) `https://github.com/mornyeapp/Mornye-Extension/tree/8070d641823881d863079b107b4b21914ec2c723/sources` and the package checks below. The eligible extensions have no unmet declared runtime requirements in this build. An acceptable manifest is only the first check.

### Reliability and maintenance

- The registry's main revision on the review date was committed December 22. Its [automated checks](https://github.com/mornyeapp/Mornye-Extension/actions/runs/51576055892) `https://github.com/mornyeapp/Mornye-Extension/actions/runs/51576055892` ran 788 tests, of which 786 passed. Both failures were in Amazon regional matching. The tests use simulated responses. They do not establish live reliability.
- [Windows issue 47](https://github.com/mornyeapp/Mornye-Extension/issues/47) `https://github.com/mornyeapp/Mornye-Extension/issues/47` includes a report on SpotiFLAC 5.2.7 with Spotify Web 1.10.6 of a certificate error affecting Home and link resolution. That report concerns an earlier package. Before shipping 1.10.9, verify normal Windows certificate handling, search, link imports and Home separately. Keep certificate validation enabled.
- The [December 19 snapshot](https://github.com/mornyeapp/Mornye-Extension/blob/4065e4e5449dc3ab5d58020047db2a43780e2a34/registry.json) `https://github.com/mornyeapp/Mornye-Extension/blob/4065e4e5449dc3ab5d58020047db2a43780e2a34/registry.json` included Amazon 2.3.24, Deezer 1.3.13 and TIDAL 1.2.23. The [November 27 snapshot](https://github.com/mornyeapp/Mornye-Extension/blob/0d7aae52eedf25336dd99310825971e054ee67e7/registry.json) `https://github.com/mornyeapp/Mornye-Extension/blob/0d7aae52eedf25336dd99310825971e054ee67e7/registry.json` included Apple Music 1.4.17. I checked these four historical package digests and manifests. Their version floors fit. Their live service access, availability, user entitlements and current support remain unverified. Historical registries can point at moving package URLs. Do not silently roll back to them.
- [Mornye v5.6.0](https://github.com/mornyeapp/Mornye/releases/tag/v5.6.0) `https://github.com/mornyeapp/Mornye/releases/tag/v5.6.0` is a separate release whose attached apps are mobile builds. The [SpotiFLAC release line](https://github.com/spotiflac-app/spotiflac-releases/releases/tag/v5.2.7) `https://github.com/spotiflac-app/spotiflac-releases/releases/tag/v5.2.7` remains at 5.2.7. Updating a version label would leave actual runtime differences unresolved.

## Options for lossless audio

**Immediately useful** — Scan an existing collection or import purchased FLAC albums. [Bandcamp's format guide](https://get.bandcamp.help/en/articles/15263234-in-which-formats-can-i-download-my-purchases) `https://get.bandcamp.help/en/articles/15263234-in-which-formats-can-i-download-my-purchases` and [Qobuz purchase instructions](https://help.qobuz.com/en/articles/369151-tutorial-how-to-download-without-qobuz-downloader) `https://help.qobuz.com/en/articles/369151-tutorial-how-to-download-without-qobuz-downloader` confirm local FLAC options. A purchase-folder importer could recognize a new album, show its track order and offer Burn. This is an import workflow, not an in-app store downloader.

**Personal server** — If you run Jellyfin, scope a compatibility review of its original-file option. Confirm server access permissions, secure credential storage, correct album order, and that the app actually saves a local file before enabling Burn. Existing Subsonic browsing and playback alone do not establish local access for burning.

**In-app download providers** — Select an authorized source and test its actual Windows sign-in, file access and supported qualities before making any provider a default. Do not silently substitute a lower-quality download. Only use material you are entitled to access and copy.

## Verification boundary

I read the registry and the package files at the exact source revision, checked each package digest and version, and compared its embedded manifest and JavaScript entry point with the published source. All 14 matched. These comparisons check consistency, not the publisher's identity or the safety of every line of code. I did not install or execute third-party packages, use accounts, contact audio services for tracks, download music or test a disc. No changes were made to the app or repository.

**Before release** — Test clean Windows setup and an existing profile, an interrupted install and repair, changed checksums, certificates, a known album search, a multi-disc release, URL handling, offline use and authorized local audio. Confirm that uninstalling or skipping provider setup leaves existing files and credentials intact.

## What the Windows CD edition already supports

Source review of the local fork at `1e4711c`, version 5.2.7 build 166. Paths below are relative to `/Users/rory/Code/spotiflac`. No live sign-ins, third-party extension execution or media transfers were performed.

- **First run.** Desktop setup includes welcome, language and folder selection. The Windows app supports extensions through the Rust backend, loads installed extensions at startup, and remembers a single active repository URL. A setup action should check for existing settings before adding anything. Sources include `lib/constants/app_info.dart:4–6`, `lib/screens/setup_screen.dart:827–833`, `lib/services/platform_bridge.dart:196–201`, `lib/main.dart:684–690` and `lib/providers/repo_provider.dart:224–245,254–305`.
- **Search and discovery.** Search, link handling and Home recommendations are separate capabilities. The app prefers a search extension marked primary, otherwise it uses the first enabled search provider. After installing, explicitly check whether the chosen provider supplies each requested capability. See `lib/models/extension.dart:54–65,238–249` and `lib/providers/extension_provider_priority.dart:182–225`.
- **Keep the existing features.** The backend already has Deezer metadata and MusicBrainz lookup support, plus 14 built-in lyrics providers with five defaults including LRCLIB. These do not establish that a full catalog search or music download provider is installed. The burner takes ordinary local audio files, so it should remain available without an online setup. See `rust_backend/crates/extensions/src/backend/metadata.rs:1–26`, `rust_backend/crates/core/src/lyrics/config.rs:5–27`, `lib/providers/extension_provider_priority.dart:437–443` and `lib/services/audio_cd_burner.dart:197–205`.
- **Windows sign-in.** The app opens the system browser and receives a callback through the SpotiFLAC protocol. Test this with each account-based extension, particularly if regular SpotiFLAC is installed too. The running app registers the protocol for the current user. See `lib/controllers/extension_auth_launcher.dart:538–549`, `lib/main.dart:723–730` and `windows/runner/main.cpp:30–62,69–85`.
- **Package review.** The app requires HTTPS for registry and package downloads. It checks a supplied SHA-256 digest, but permits an omitted digest. It also checks the extension manifest’s minimum app version and required runtime features. Approve exact package versions and independently recorded digests before automated installation. See `rust_backend/crates/extensions/src/repository.rs:215–240,417–455`, `rust_backend/crates/extensions/src/repository/package.rs:67–100` and `rust_backend/crates/extensions/src/environment.rs:659–700`.
- **Repair and backup.** The app can install multiple files, reconcile priorities, and check health where an extension declares checks. Backups store the registry URL, enabled state, settings and download/metadata priorities. Missing extensions are fetched by ID from the current registry without enforcing their saved version. Only settings marked secret are filtered by the export option. Build a clean preset from an explicit allowlist of non-sensitive fields instead of shipping a personal backup. See `lib/providers/extension_provider.dart:289–321,448–490,638–704,711–823` and `lib/providers/extension_provider_priority.dart:406–425`.

## Package verification record

Each digest is for the packaged extension at the reviewed revision. A new package needs a fresh review.

| ID | Version | SHA-256 |
|---|---|---|
| `spotify-web` | 1.10.9 | `ba3ee09a3cb8cf5093c25195d4dc87f08f3f532fc8e9ea64aa5fa2e8ea51b1cb` |
| `amazon` | 2.3.26 | `0ca5cfe13b2cd36f92c2dba9b8ddb99c13c2fd5c34c227ed4beaed69389765c3` |
| `apple-music` | 1.5.11 | `0b67b4b81eebb2446575ba59e207683fa5fe05754ce12ed133af61de40adf8c0` |
| `soundcloud` | 1.0.16 | `b4e1b3743732d397eb75783ff9cc5db0da7b90c6e6d5dcd9ee475272a16c8cb2` |
| `ytmusic-spotiflac` | 2.4.10 | `ca696d6be93ce7b3f245bc3458ae7914bd1a5b62f5faf50ff8529728e43d5094` |
| `deezer` | 1.3.15 | `f0d41d0ce182f60053b22a1ff919133455c79d73d800a469790a7f67e9ab6c2a` |
| `qobuz-web` | 1.2.33 | `c2ffd236d1789f8f053fbf1a0a3cc6f8dc517ed223b2ec1be37ccffc7d44da0d` |
| `tidal-web` | 1.2.25 | `0a9159566186a76c13e0bdc6a53bb1ba990ff3b366e40b2f48ed8295d840a414` |
| `bugs-music` | 2.0.7 | `f2303820ad05c32d58890b3de0e8516d3a49867945473173a27beca1ce150c87` |
| `melon-music` | 2.0.7 | `7d42fc931a4b5c7494b54db799809a16f35812bd44097ebccc89fa1685fa63be` |
| `genie-music` | 2.0.7 | `f04692d3233d3555838ba86fd202c8250f4ed7c6e68dd2c78b6549a7a258f8d0` |
| `jiosaavn` | 1.0.10 | `e35852c5ced6b0ea651eea0867c5dac46c79482c4ae4602185186621b4044887` |
| `beatport` | 1.0.4 | `dcf290d1679ae2c2000f8f987306965bc404c8e5d088c5f63389b944b26c4712` |
| `jellyfin` | 1.1.1 | `9e039387b730a6a613753525bf025dd824713a04d08a48ea35b7fbc6438927b6` |
