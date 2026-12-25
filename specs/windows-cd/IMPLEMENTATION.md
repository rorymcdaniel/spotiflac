# Maintaining SpotiFLAC CD 5.6.0

The clean rollback point is 1e4711c838f431b7243a439a97ca8c6e6801c32f. The documentation handoff at 2282945cb also remains on windows-cd-installer. Neither that branch nor main was rewritten. The independent upstream histories had no shared ancestor. The cd/mornye-5.6.0 branch imports Mornye v5.6.0+184 from fc3503a6bb840b60b73df3234f2052652e5660f4 at 2586c6879. Commit b37191fae removes upstream publishing workflows and provides the comparison run. Use the Desktop workflow only.

## Carry-forward inventory

All 23 paths from db1e3ff through 1e4711c are accounted for below. Paths within a group are relative to the indicated folder.

| Area | Original paths | Disposition |
| --- | --- | --- |
| Distribution | .github/workflows/desktop.yml, README.md | Replaced with x64 manual workflow and CD introduction above retained upstream documentation |
| Strings | lib/l10n/arb/app_en.arb | Ported to current generator. New messages fall back to English in other locales |
| Resolution | lib/providers/playback_provider.dart | Read-only preview uses the new batch resolver. Normal missing-file recovery and removal remain on playback |
| Album pages in lib/screens | album_screen.dart, downloaded_album_screen.dart, local_album_screen.dart | Online album resolves in track order. Both library views pass album context to the shared desktop menu |
| Library in lib/screens | queue_tab.dart, spotiflac_library_screen.dart | Mixtape entry preserved in Queue and in renamed mornye_library_screen.dart |
| Engine and interface | lib/services/audio_cd_burner.dart, lib/widgets/audio_cd_dialog.dart, lib/widgets/desktop/library_track_menu.dart | Ported to desktop FFmpeg and current file API, with recorder, multi-disc and selection flows |
| Windows scripts | scripts/package_windows.ps1, scripts/test_windows_cd_installer.ps1 | Adapted for Inno, bundle hashing, legacy upgrade and uninstall |
| Tests in test | audio_cd_burner_test.dart, audio_cd_dialog_test.dart, desktop_list_screens_test.dart, playback_path_resolution_test.dart, playlist_playback_test.dart | Ported, with real PCM checks and resolver signature changes |
| Windows | windows/CMakeLists.txt, windows/runner/CMakeLists.txt, windows/runner/audio_cd.cpp | Ported separate IMAPI2 writer and both build/install targets |
| Installer | windows/installer/spotiflac.iss | Rebased on windows/installer/mornye.iss with the existing CD AppId, paths and upgrade rules |

The initial CD port is 388b80a3a. Identity and migration start at 12da82554. Packaging starts at 4775fd019, setup at 9bfe345ff, upgrade tests at 1dc5b2fd2 and the native fixture at 6ec4e174c. Subsequent changes and their exact order are in the first-parent history.

## Trust and data

Preset revision 8070d641823881d863079b107b4b21914ec2c723 supplies Spotify Web 1.10.9 for discovery only and optional Jellyfin 1.1.1 for a user's own server. The catalog, archive and complete manifest hashes are in lib/services/cd_preset.dart. The immutable catalog freezes the reviewed versions. New approved versions ship through a reviewed CD update. Other catalogs and manual installations remain the user's choice. Jellyfin originals can be lossy. A CD conversion cannot recover missing information.

Windows app replacement and remote release announcements are disabled. Close the app and install a verified CD setup manually. The old roaming profile under SpotiFLAC stays intact. On upgrade the runner holds the legacy mutex and copies a closed set including WAL files into staging before renaming it to SpotiFLAC CD. A restored or already migrated profile takes precedence. Ambiguous imports need confirmation. The original audio paths are shared, so file edits or deletions can affect both editions. Reauthenticate if Windows cannot recover a protected session.

## Upstream comparison

Upstream job 159387963305 had 14,205 passes, 42 failures and 32 skips. See upstream-skips.txt for the skipped cases. The clean-tag reproduction used run 51804857254, job 160156243532, Flutter 3.50.4 on Ubuntu, expanded reporter and the 21 paths in upstream-suites.txt. It passed 262 cases and failed 40. The unsteady mouse click and per-song playback speed/pitch cases did not reproduce. Windows job 160156243116 exercised the original Rust core/extensions and desktop build.

A second clean-tag comparison (job 160185461882) also passed 262 and failed 40. The unsteady-click failure in upstream job 159387963305 recurred in candidate runs 51812105551 and 51814034511. Both styles click Second song, and DesktopDoubleClick remembers its target across tests for 500 ms of wall time. Resetting it in the song-drag fixture isolates the tests exactly as in desktop_list_screens_test.dart. The production gesture code and click assertion are unchanged.

The seven corrected expectations cover the app-state schema (6 with resume state), multi-artist source filtering with explicit grouping, the missing-wishlist lookup and copy in three Home layouts, and Radio visibility in two startup layouts. The other 33 individual names are recorded in upstream-failures.txt. These are upstream defects or stale fixtures. Comparison logs retain their full failure output.

| Family | Reproduced signature |
| --- | --- |
| Donation/remote config | Multiple widget exceptions or missing goal rows |
| Audio compare and lyrics editor | 9.4 and 12 pixel overflows |
| Cast and iOS output | Missing controls, false result or 23.24 vs 24 pixel height |
| Cover viewer, header and Rewind | Missing share actions, 16 vs 8 spacing, share returns false |
| Material Home search | Four differing reference hashes. The comparison also checks actual clean-tag hashes |
| Artist picture | Ten-minute timeout in the menu test |
| Link lyrics and metadata | Extra reply after disposal and 0.1 pixel transition offset |
| Material selection and update prompt | Widget identity mismatch and three action positions instead of one |
| Metadata separator | Comment finder matches multiple labels |

## Next upstream version

1. Preserve the last verified setup, SHA-256, tested commit and verification report. Fetch the new tag into an isolated ref and verify its peeled revision. Create a separate worktree from the working CD branch.
2. Import the reviewed upstream delta, retaining notices and these records. Keep the manual workflow isolated from upstream publication and credentials. Resolve changes against the inventory above and compare a clean-tag run under matching tool versions.
3. Review registry bytes, filenames, manifests, permissions, credentials, feature requirements, server behavior and hashes again. Update the preset and compatibility tests together. Do not move pinned users to unreviewed package bytes.
4. Refresh app version, build define, installer tests and legacy fixture reference. Dispatch desktop.yml on the candidate SHA. Check the required jobs, compare failure names and signatures, then compare the setup hash in the runner log, artifact API and local download. Retain the previous profile and installer until a hardware check succeeds.
