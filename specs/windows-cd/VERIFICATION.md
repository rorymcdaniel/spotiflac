# Windows build, acceptance tests and delivery

Use this with `specs/windows-cd/README.md`. Run the checks on the actual integration branch. Record tested commits, tool versions, command lines, operating systems, results, failures and evidence. The following are release requirements and historical reference points. A prior successful run does not count as verification of the new version.

## 1. Establish the comparison

- The [5.2.7 CD installer run](https://github.com/rorymcdaniel/spotiflac/actions/runs/51802100115) `https://github.com/rorymcdaniel/spotiflac/actions/runs/51802100115` installed 151 payload files, verified their hashes, both shortcuts, recorder enumeration, the loaded connectivity DLL, a responsive window after 20 seconds and uninstall. The new file count may differ. The old run did not verify a physical burn.
- Prefer the SHA-256-checked 5.2.7 installer in Rory’s Downloads folder as the rollback copy. GitHub artifact `17854084809` expires 25 March 2027. For hosted upgrade checks, fetch the old artifact from this fork by ID and verify the installer against the digest in the spec. If expired, rebuild the exact old commit and test its identity and behavior, preserving the original verified copy. Do not expect a rebuild to have identical installer bytes.
- The [Mornye release run](https://github.com/mornyeapp/Mornye/actions/runs/51570386318) `https://github.com/mornyeapp/Mornye/actions/runs/51570386318` built Windows x64 and ARM64. A notification failed. The separate [Flutter test job](https://github.com/mornyeapp/Mornye/actions/runs/51570514550/job/159387963305) `https://github.com/mornyeapp/Mornye/actions/runs/51570514550/job/159387963305` reported 14,205 passes, 42 failures and 32 skips. Inspect the actual failures, including state migration, library filtering, Home and startup settings. The number 42 is not an allowance for regressions.
- Reproduce affected baseline failures on the pinned unmodified tag under matching conditions. Save test names and failure signatures. Run the same selections on the port. Resolve any failure affecting this product and any new regression. Document unrelated reproducible upstream failures and skips explicitly. Do not silence failing tests or use a global passing status as proof.

**Pass** — The baseline, source tag, test environment and fallback are identified, and each observed failure has an owner and a disposition.

## 2. Build the right binaries

Keep the fork’s manual `.github/workflows/desktop.yml` entry point so it can be dispatched against the integration branch. The default branch already knows this workflow. Check for changes before relying on a dispatch. Build from the candidate SHA. Never pass the previous `windows_run` input or reuse an old ZIP for the new release.

1. Start from the pinned Mornye Windows job. Use its `.fvmrc` (3.50.4), `rust_backend/rust-toolchain.toml` (1.100.1), locked dependencies, desktop engine override when present, patched Flutter setup and native targets. Preserve established action SHA pins. On the reviewed x64 recipe the runner is `windows-2022` and Rust target is `x86_64-pc-windows-msvc`. A Server runner establishes Windows packaging and startup, not direct Windows 11 device testing.
2. Run the pinned Rust extension/core tests and Windows backend build. Stage matching LGPL FFmpeg, FFprobe and notices through `scripts/fetch_desktop_ffmpeg.sh`. Use `scripts/setup_flutter_windows.ps1`, `flutter pub get`, `dart scripts/gen_l10n.dart` and `dart scripts/prepare_flutter_sdk.dart` in upstream order. Run analysis and the Flutter checks below. Build with `flutter build windows --release --target lib/main.dart` and the candidate Git commit define plus required non-secret product configuration. Keep optional integrations disabled when credentials are absent.
3. Compile and install `spotiflac_cd.exe` using the runner’s CMake target and dependencies on `ole32`, `oleaut32` and `shlwapi`. Check every application EXE and DLL architecture, app snapshot, runtime libraries, required plugins, FFmpeg tools, licenses and notices. Run the bundled tools from the actual staging directory. Ensure the correct Rust library loads. Check the helper’s `list` command and exit status even when there are no drives.
4. Use the CD edition’s Inno Setup packaging path with the **new** verified bundle. Ensure packaging fails if a required DLL, snapshot, CD helper or tool is removed. Include every required file and directory. Check executable file version, app About text, installer, artifact name and Git revision for consistent identity. Preserve license obligations and attribution in the shipped application and source.
5. Remove upstream’s informational `continue-on-error: true` from the required x64 path. Make upload depend on successful build, install, upgrade and acceptance checks. Allow separate diagnostic logs on failure with secrets redacted. Keep unrelated platform failures isolated. Use a pinned `actions/upload-artifact` supporting `archive: false` and a single setup EXE. The previous working pin was `cf430e030ddbb5b0abf93d22962f4752f3646cd9`. Avoid archive nesting.
6. Restrict Actions permissions to the jobs’ needs. Use disposable GitHub-hosted Windows runners for unattended installation. The fork is public. Use only synthetic fixtures and runner-local credentials. Keep release publishing, private signing data and external notifications out of this build. Preserve the fork's manual testing route when signing is unavailable.

**Pass** — A reproducible x64 Release bundle and per-user installer exist for this commit. A deliberately incomplete bundle fails validation. The workflow cannot present an untested x64 artifact as ready.

## 3. Prove the product works

Exercise the actual application wiring. Unit tests supplement installed-app tests. Keep a record for each row with the test name or manual steps, expected and observed outcomes and a sanitized evidence path. Implement missing tests as part of the port.

| ID | Exercise | Required outcome |
|---|---|---|
| P1 | Fresh profile, no prior repository, Recommended setup | One approval installs the reviewed choices, no URL prompt, correct source pins and defaults. Search, Home, metadata, artwork, lyrics, local files and downloads show truthful independent status. Restart retains choices. |
| P2 | Real provider packages and search | Load the exact reviewed extension through the Windows runtime. Exercise a metadata-only search, link resolution, album detail and Home. Check returned fields and order. Use recorded or synthetic responses for deterministic coverage and a live metadata-only smoke check where available. Record remote outages separately. Never report a mock as live. |
| P3 | Authorized download to disc preparation | Connect a real provider to a disposable controlled library such as Jellyfin with a synthetic, nonmusical FLAC test signal. Authenticate using the supported flow, browse, save the original locally, verify decoded PCM identity, inspect metadata, index it, reopen offline, select it in an album and mixtape and prepare the correct PCM. Do not depend on personal credentials or retrieve protected music for testing. A mocked download alone cannot pass this row. |
| P4 | Bad credentials, canceled sign-in, missing server, expired login, unavailable track and lossless-only selection | Clear next action, no false success, no secret in messages or logs, no arbitrary fallback or silent quality reduction. Already working components remain usable. |
| P5 | Existing registry, duplicate ID from a different source, intentionally disabled provider, custom folder and priorities, restored backup | Preserve provenance, order, disabled state, paths and defaults. No duplicate install or silent source change. Verify 5.2.7 single-registry migration into the 5.6.0 ordered list. |
| P6 | DNS timeout, invalid certificate, HTTP failure, changed or missing digest, mismatched ID/version, unsupported host feature, interrupted install and conflicting update | Reject unsafe or incompatible bytes before running them. Retain the previous working extension. Reopening or retrying is safe. Healthy components are untouched. Background updates and restore cannot bypass verification. |
| P7 | Offline first start, Skip, repeated clicks, mid-setup restart, Repair, later opt-in from Settings | Reach Library without a network call blocking startup. Only one install operation per selection. Retry failed components, preserve completed work and never trap the user in setup. |
| C1 | Album, multi-disc, local album, downloaded album, library More menu and selected-track context menu | Correct entry points, one disc at a time, expected track order. Missing/offline files remain in history. Mixtape additions, moves, removals and retry preserve edits. |
| C2 | Real bundled FFmpeg on Windows with nonmusical test signals, rate changes, short and partial-sector inputs, Unicode filenames and spaces | Correct ordered 16-bit little-endian stereo output at 44.1 kHz, exact sector alignment and padding. Verify decoded sample data and lengths. No dependency on a developer’s PATH. |
| C3 | Empty, corrupt, missing, unsplit CUE, 0/1/99/100 tracks, exactly 80 minutes, one sector over, smaller disc, low disk space, no recorder, removed recorder and missing helper | Clear reasons. No write for invalid inputs. Clean staging after failures and success. Exercise exact limits with efficient fixtures. |
| C4 | Fake writer, delayed finalization, drive error, app close, retry | No write until all tracks prepare. No accidental erase, duplicate write or early success. Release locks and preserve the project on failure. Avoid force-closing the app during a burn or upgrade. |
| W1 | Clean per-user install with default choices, then launch from the shortcuts with a different working directory | All payload files hash-match the verified bundle. Both links target the installed executable. Loaded modules include `connectivity_plus_plugin.dll` from the installation. Verify responsive main window after at least 20 seconds and no hidden startup error. |
| W2 | Actual 5.2.7 CD setup, seeded synthetic profile and local album, upgrade in place, second run, failed migration and rollback | One CD edition entry in Installed apps, old shortcut choice retained, data and extension preferences preserved, no stale incompatible plugin loaded. Restart proves idempotence. Test rollback against the untouched legacy profile, including an interrupted migration. |
| W3 | Regular SpotiFLAC or stock Mornye present, callback while closed and running, update check and uninstall | Correct process and app identity. No cross-edition replacement. Uninstaller removes only CD-owned binaries, shortcuts and associations. Retain unrelated installations, user data and all music. Verify uninstall by running it. |
| W4 | Reinstall with desktop shortcut disabled, then update | Start Menu shortcut works, disabled desktop shortcut stays absent, no duplicate entries. |

For P3, a temporary local server can run in the Windows job or an isolated test network. Do not expose it publicly. Use documented per-server permissions and secure transport. If a private certificate is required, trust only the explicit fixture in the isolated test environment. Keep production TLS checks intact. If an authorized source is genuinely unavailable, document the blocker and the remaining test. Do not mark full download integration complete on metadata alone.

Start with the following test families. Confirm current names against the integration tree and add tests for any missing coverage.

- Port `test/audio_cd_burner_test.dart`, `test/audio_cd_dialog_test.dart` and the fork’s changes to `desktop_list_screens_test.dart`, `playback_path_resolution_test.dart` and `playlist_playback_test.dart`. Keep macOS-only checks conditional. Provide independent Windows coverage of raw PCM and drive discovery.
- Extend `test/setup_screen_desktop_test.dart`, `setup_restore_backup_test.dart`, `repo_multi_source_test.dart`, `repo_multi_source_ui_test.dart`, `extension_auto_update_test.dart`, `extension_backup_restore_test.dart`, `desktop_updater_test.dart` and the relevant migration and native bridge tests. Verify a narrow desktop window, keyboard-only use and high Windows display scaling.
- Run `cargo test -p mornye-extensions -p mornye-core --target x86_64-pc-windows-msvc` from `rust_backend`. Run the upstream Windows smoke set, the new suites and broader analysis/regression checks. Confirm that conditional skips are justified.
- Adapt `scripts/test_windows_cd_installer.ps1` for installed-file comparisons. Inno Setup can add a 32-bit `unins000.exe` to an x64 install. Validate the application bundle before packaging and compare its files after installation. Test Inno’s uninstaller separately.

**Physical disc check.** On available authorized hardware, with explicit permission to use blank media, burn a short two-track synthetic audio CD and verify finalization, track boundaries, sequence and playback in a standalone player. If hardware is unavailable, deliver the verified installer with a clearly labeled untested hardware step. Provide Rory a short first-disc checklist. Do not claim a physical burn based on a successful `list` or simulated writer. Report Windows 11 device coverage separately from hosted runner coverage.

## 4. Deliver and prove the exact download

Use the fork and a branch authorized for the implementation. Adapt the example if the branch or workflow name differs. Never dispatch a stock release or publish an external announcement as a side effect. If a run fails, read the failing step, fix the cause and repeat the affected tests on the new SHA.

```sh
gh workflow run desktop.yml --repo rorymcdaniel/spotiflac --ref cd/mornye-5.6.0
gh run list --repo rorymcdaniel/spotiflac --workflow desktop.yml --branch cd/mornye-5.6.0 --limit 5
```

Take the ID from the dispatch result and match its head SHA to the intended commit. Set `RUN_ID` to that exact numeric ID before continuing.

```sh
gh run watch "$RUN_ID" --repo rorymcdaniel/spotiflac --exit-status
gh run view "$RUN_ID" --repo rorymcdaniel/spotiflac --json headSha,conclusion,jobs,url
gh api "repos/rorymcdaniel/spotiflac/actions/runs/$RUN_ID/artifacts" --jq '.artifacts[] | [.id,.name,.digest,.size_in_bytes,.expires_at,.expired]'
```

1. Require the Windows build and installer-validation jobs to have actually passed on the reviewed SHA. Download the exact published artifact into a temporary directory. Inspect the bytes and name and verify that the user-facing artifact is a single Windows installer. Compare its SHA-256 to the one recorded on the runner for the tested EXE and the raw artifact digest. Investigate any difference before delivery.
2. Save the verified file at `/Users/rory/Downloads/SpotiFLAC-CD-v5.6.0-windows-x64-setup.exe`. Preserve prior installers. If a different file exists under this name, use a revision suffix. Run `shasum -a 256` on the saved file. Keep the original 5.2.7 rollback path and checksum in the release record.
3. Return the working GitHub artifact link, sign-in requirement and expiration, the Mac path, file size, version, SHA-256, source branch and commit. Give short Windows installation, first setup, CD and rollback steps. State whether Windows code signing was available. An unsigned build may trigger SmartScreen. Keep Windows protections enabled.
4. Include the results for P1–P7, C1–C4 and W1–W4, plus actual physical device coverage and service/account limitations. Distinguish fully verified features, untested external services and opt-in features. For an incomplete release, identify the failing requirement rather than declaring success.
5. In all user-facing output, immediately follow each clickable link with the complete destination in inline code. For a local file use an absolute path with literal spaces. A plain inline-code path alone is also suitable. If delivering local HTML, print the full absolute path as plain inline code first, then open it in the requested or default browser.

**Done** — Rory can install the verified CD edition from a single EXE. The approved source-to-local-file workflow, search, CD preparation, upgrade, repair and uninstall have evidence. A future maintainer can reproduce the artifact and explain which upstream revision, fork changes and provider versions it contains.
