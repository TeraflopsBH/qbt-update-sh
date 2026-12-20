# qBitTorrent Updater (`qbt-update-sh`)

## Overview

A Bash updater for `qbittorrent-nox` on DietPi. It downloads the static executable published by [userdocs/qbittorrent-nox-static](https://github.com/userdocs/qbittorrent-nox-static), allowing users to install a newer upstream build than may be available from the distribution package.

**This script replaces the executable installed at `/usr/bin/qbittorrent-nox`. Review the source before running it, and keep a separate backup of important system configuration.** This project is a work in progress.

## What the updater does

On launch, the script verifies root privileges, checks for the DietPi marker, and offers an optional [updater self-update](#updater-self-update). It reads DietPi's machine-readable software list and checks the qBittorrent executable and systemd service before offering any update:

- If both the executable and service are missing, the menu offers **Install qBittorrent through DietPi**, optional backup-purge actions when saved artifacts exist (see [Post-uninstall backup purging](#post-uninstall-backup-purging)), and **Exit**. It does not offer Update yet.
- If only one component is present, the menu offers a DietPi repair/reinstall action, optional backup-purge actions when saved artifacts exist, and **Exit**. Updating stays disabled until both components are detected.
- After installation/repair succeeds, the script returns to the main menu. The user must explicitly choose Update as a separate operation.
- When both components exist, the menu offers **Update qBittorrent**, **Restore a previous backup** when DietPi confirms qBittorrent is installed and backups exist, **Uninstall qBittorrent through DietPi** when qBittorrent is installed, and **Exit**.
- If DietPi marks qBittorrent installed but both executable and service are missing, the repair action uses `dietpi-software reinstall qbittorrent`; otherwise it uses `dietpi-software install qbittorrent`.

The menu shows the running and available updater versions, installed and available qBittorrent versions, service status, DietPi software state, and number of local executable backups. The available qBittorrent version comes from `userdocs/qbittorrent-nox-static` release metadata; it is not a prediction of the package version DietPi would install. The updater availability row identifies whether it came from a GitHub release or the `main` fallback.

The optional binary-version lookup has an 8-second timeout and is cached for up to five minutes. If helpers, network access, or valid metadata are unavailable, the menu explicitly shows that availability could not be determined and still permits local recovery. Choosing Update fetches fresh metadata and shows installed → target versions again before final confirmation. If DietPi cannot verify the software state, restore and uninstall are disabled rather than guessing from leftover files.

All user cancellations return to the main menu without applying the cancelled action. This includes declining install/repair, declining dependency installation, cancelling restore/uninstall/purge confirmations, cancelling update confirmation, and cancelling architecture or libtorrent selection. Invalid confirmation entries warn and re-prompt rather than exiting; the only normal way to end the session is to choose Exit. After an operation completes, the main menu is shown again.

### Updater self-update

Starting with v2.3, the script checks for a newer version of `qbtupd.sh` after verifying root privileges and the DietPi installation. This updates the updater script itself. Updating the qBittorrent executable remains a separate menu action with its own confirmations.

- Before checking for updates, the script checks its required helpers, including `curl` and `jq`. If any are missing, the existing dependency installer lists the missing commands and packages and asks permission to install them with APT. It uses `apt-get update` followed by `apt-get install --no-install-recommends --no-upgrade` for missing packages, then verifies the commands again. Declining installation or an installation failure skips self-update and continues to the menu with the current script; local restore remains available without network helpers.
- With the required helpers available, the script queries this repository's latest release. With `jq` available to read the response, it uses the release tag and its `qbtupd.sh` asset. If the API cannot be read or supplies no tag, it falls back to the `SCRIPT_VERSION` declaration and script on `main`. That fallback can offer changes merged into `main` before a release is published.
- If a newer version is found, the script asks whether to download and run it. The default is **No**. Declining continues startup with the current version. If neither version lookup succeeds, startup continues without a self-update.
- Before running the download, the script checks that it is non-empty, has a Bash shebang, passes `bash -n`, and declares a `SCRIPT_VERSION` matching the advertised version and newer than the running version. The downloaded script is read as data during version validation; it is not sourced.
- When running from a writable file, it stages the replacement in the same directory, requires a successful backup named `<script-path>.v<old-version>.bak`, atomically replaces the script, and runs the new version with the original arguments. Download, validation, staging, backup, or replacement failures leave the current script running.
- When running from a pipe or a non-writable path, it runs the validated download from a temporary file instead of replacing the original file.

Copies older than v2.3 do not have this feature; download a newer release manually to start using it. No helper packages are installed without confirmation, and no package upgrades are requested.

### Update workflow

1. Shows the update safety notice and waits for explicit confirmation.
2. Checks the helper commands required for updating. If commands are missing, it lists the commands and APT packages, explains the operations, and asks permission before running `apt-get update` and installing packages with `--no-install-recommends --no-upgrade`. APT and `systemctl` must already be available.
3. The main menu offers Update only when both `/usr/bin/qbittorrent-nox` and `qbittorrent.service` exist. If both are missing, it asks permission to install qBittorrent via DietPi first; if only one exists, it offers a DietPi repair/reinstall action. After the install/repair succeeds, it returns to the menu and waits for a separate Update selection.
4. Verifies that the service's `ExecStart` references the target executable, checks HTTPS access to GitHub, and fetches and validates the release metadata.
5. Displays installed and latest qBittorrent versions, then asks you to select the architecture and libtorrent **2.1** (default), **2.0**, or **1.2**.
6. Shows a final confirmation screen. It waits for approval before downloading or changing the executable.
7. Downloads the selected asset and validates that it is non-empty, an ELF executable for the selected architecture, runnable for its `--version` self-test, and reports the expected qBittorrent version.
8. Stages the candidate in `/usr/bin` and creates a timestamped backup of the current executable. It then stops qBittorrent and saves the current `qBittorrent.conf` under `/var/backups/qbt-update-sh/` using the same backup identifier, pairing the config snapshot with that executable version.
9. Atomically replaces the executable and starts the service. If replacement or startup fails, it attempts to restore the previous executable, pre-update configuration, and service state. The paired configuration snapshot is retained for a later restore.
10. After a successful update, offers cleanup choices for older backups. The backup created for the current update is always retained.

### Restore workflow

1. Requires DietPi to report qBittorrent as installed. A leftover service file or executable backup alone is not treated as proof that the complete installation exists.
2. Verifies that `qbittorrent.service` points to `/usr/bin/qbittorrent-nox` and locates the non-empty qBittorrent configuration file associated with that service's user/profile. If the existing configuration cannot be located, restore is refused rather than risking startup with a new profile and default WebUI credentials or port.
3. Scans `/usr/bin/qbittorrent-nox.*.bak` and presents compatible backups newest first. Files must be regular, non-empty ELF executables, match the detected host architecture, and pass their `--version` self-test.
4. Shows each candidate's qBittorrent version, filename and size, then asks the user to select one and confirm the restore.
5. Stages the selected executable before stopping the service. If an executable is currently installed, it saves that version as a new timestamped safety backup and saves a private pre-restore copy of the current `qBittorrent.conf` for rollback.
6. If the selected executable has a matching pre-update config snapshot from an updater-managed update, the script applies that version-matched configuration before starting the restored executable. This matters because a newer qBittorrent version may migrate settings that an older version cannot use correctly.
7. If the restored binary changes the selected configuration snapshot on startup, the script offers to reapply that snapshot and restart qBittorrent. If recovery fails, it attempts to restore the previous executable and the pre-restore configuration.
8. Older executable backups created before config snapshots were paired will be labelled as legacy backups. For those, the script offers any existing saved config snapshots for manual selection; these are not guaranteed to match the chosen executable, so choose carefully. If no suitable snapshot exists, unsaved pre-upgrade settings cannot be reconstructed.
9. Retains the selected source executable backup, any new executable safety backup, and the configuration snapshots. Removing an older executable backup through the cleanup menu also removes its paired config snapshot; restore itself does not run that cleanup menu.

Restoring an executable and its configuration does not roll back downloaded files or the full torrent session state. Configuration recovery is best-effort; retain the displayed configuration snapshot path if WebUI credentials or ports need to be recovered manually.

### Uninstall workflow

1. Offered only when DietPi confirms qBittorrent is installed.
2. Shows a confirmation screen and asks permission before running `/boot/dietpi/dietpi-software uninstall qbittorrent`.
3. Stops the service when it is active and saves a private copy of `qBittorrent.conf` first if the service profile can be identified.
4. Leaves the updater's timestamped executable backups untouched and checks DietPi's reported software state after uninstall.

The uninstall action deliberately delegates software removal to DietPi rather than manually deleting package files or service definitions. The configuration snapshot protects settings such as the WebUI username, password hash and port, but it does not include downloaded payloads or the complete torrent session state. DietPi may remove qBittorrent's user/profile data as part of its own uninstall process.

### Post-uninstall backup purging

When qBittorrent is absent or incomplete (for example, after uninstalling), the menu can offer backup-purge actions alongside the DietPi install/repair option:

- **Purge saved config backups:** Shown when `qBittorrent.conf.*.bak` snapshots exist in `/var/backups/qbt-update-sh/`. Displays the count and total size, verifies the directory is not a symlink, asks for confirmation, removes the config snapshots, and removes `/var/backups/qbt-update-sh/` if empty while keeping `/usr/bin/qbittorrent-nox.*.bak` files.
- **Purge config + binary backups:** Shown only when both config snapshots and `/usr/bin/qbittorrent-nox.*.bak` files exist. Runs the config backup purge confirmation first and then the binary backup purge confirmation separately so executable rollback binaries are not removed by accident.

The updater does not publish releases or change release assets. The binary-update workflow does not intentionally modify existing qBittorrent settings. If qBittorrent was absent, the separately approved DietPi installation may create its initial configuration.

## Requirements

- DietPi Linux, APT (`apt-get`), and the expected `qbittorrent.service` systemd unit. The `systemctl` command must already be available.
- Root privileges. When run as a non-root user, the script explains the requirement and exits; it does not automatically re-run itself through `sudo`.
- The updater checks for every external helper command it uses. If commands are missing, it lists the required packages and asks for consent before running `apt-get update` and installing only those packages, with `--no-install-recommends --no-upgrade`. It verifies the commands again after installation. No package installation happens without an explicit yes.
- An interactive terminal (the script reads confirmations and menu choices from `/dev/tty`), the DietPi software manager, and `systemctl`. The update workflow requires HTTPS access to GitHub; restoring a local backup does not require GitHub access. If helper packages are missing, installing them through APT may require network access.

## Usage

### Option 1: download and run

Inspect the script first if you do not already trust its source. The following commands download the latest published script and then run it interactively with root privileges. The updater waits for explicit consent before proceeding, installing missing helper packages, optionally installing qBittorrent through DietPi, and performing the final binary replacement:

```bash
curl -fsSL https://github.com/TeraflopsBH/qbt-update-sh/releases/latest/download/qbtupd.sh -o qbtupd.sh
less qbtupd.sh
sudo bash qbtupd.sh
```

### Option 2: run directly from a pipe

After reviewing the source, you can also execute the current `main`-branch script directly from standard input:

```bash
curl -fsSL https://raw.githubusercontent.com/TeraflopsBH/qbt-update-sh/main/qbtupd.sh | sudo bash
```

The script reads interactive confirmations and menu selections from `/dev/tty`, not from standard input, so the pipe is not consumed by prompts. Run this only from an interactive terminal. As with any remote-script execution, inspect and trust the source before running it as root.

### Option 3: manual download

1. Download `qbtupd.sh` from the repository.
2. Review the contents.
3. Run it with root privileges:

```bash
sudo bash qbtupd.sh
```

## Recovery notes

- The main menu offers restore only when DietPi confirms qBittorrent is installed and backup files matching `/usr/bin/qbittorrent-nox.*.bak` exist. Only compatible backups that pass the executable checks are selectable.
- Each new updater-created executable backup is paired with the pre-update `qBittorrent.conf` snapshot sharing its timestamp/PID identifier in `/var/backups/qbt-update-sh/`. Restore applies that version-matched config and retains a separate safety copy of the currently installed config.
- Older executable backups created before this pairing feature have no linked config snapshot. The restore menu explicitly warns about this and offers existing config snapshots for manual selection. If no suitable snapshot exists, settings that were never backed up cannot be reconstructed.
- When an executable is present, restore creates a safety backup of it. If the executable is missing, a failed restore attempts to return the target to that absent state.
- Restore retains the chosen source backup and any safety backups. It does not run the executable-backup cleanup menu.
- The uninstall menu action runs `dietpi-software uninstall qbittorrent` only after explicit confirmation, preserves a private qBittorrent configuration copy when one can be identified, and leaves updater executable backups untouched.
- Post-uninstall backup purges require explicit confirmation and warn before deleting saved configs or rollback binaries; if you use the combined purge option, note that the first confirmation banner currently still labels binaries as untouched even though a separate binary-purge confirmation follows.
- After a successful update, the current update's backup is never removed by the cleanup menu. The options only manage older backups.
- If the service does not start after an update, inspect logs with `journalctl -u qbittorrent.service`.
- Automatic rollback is best-effort. If the service was active before the update, the script attempts to restart it after rollback; if it was inactive, the script leaves it stopped.
- Keep a separate backup of important system configuration; executable rollback does not reverse unrelated system or configuration changes.

## Testing status

The script changes should be checked with `bash -n qbtupd.sh`, the piped-execution/sourcing regression test, ShellCheck, `tests/test_dietpi_software_state.sh`, `tests/test_menu_cancellation.sh`, `tests/test_self_update.sh` (offline self-update validation, failure handling, and execution), and `tests/test_status_formatting.sh`, which verifies that INFO, OK, WARN, and FAIL badges have consistent fixed-width labels. Then test in a disposable DietPi environment before using them on a live installation. In particular, test install-first routing, successful DietPi install/reinstall, HTTP failures, malformed metadata, wrong-architecture downloads, paired-config restore, legacy backups without paired configs, configuration changes after restore, config-recovery fallback, the DietPi uninstall command, post-uninstall config/binary purge flows (including invalid confirmation inputs), and service-start failure. Do not assume a successful shell syntax check proves the updater works on every DietPi version.

## Upstream project

- [userdocs/qbittorrent-nox-static](https://github.com/userdocs/qbittorrent-nox-static)
- [This repository](https://github.com/TeraflopsBH/qbt-update-sh)

## Development

Run `bash scripts/check.sh` to check all Bash scripts with syntax checks, ShellCheck, and the test suite. GitHub Actions runs the same command on pushes and pull requests. See [CONTRIBUTING.md](CONTRIBUTING.md) for the branch and pull request workflow.

## Publishing future releases

Change the version in **one place**: `SCRIPT_VERSION` near the top of the root `qbtupd.sh`. For example:

```bash
readonly SCRIPT_VERSION="2.5"
```

Use two or three numeric components, such as `2.5` or `2.5.1`. The startup banner and menu display this value, the `main` self-update fallback reads it, the self-update tests calculate newer mock versions and backup names from it, and the release workflow derives the tag from it. The source comment points to the constant instead of repeating the version number. No test fixtures or generated header need manual version edits.

### Publish with Run workflow

1. Change `SCRIPT_VERSION` on a working branch alongside the changes to release. Run `bash scripts/check.sh`, open a pull request to `main`, and merge after checks pass. The self-update fallback can discover the new version as soon as it is merged.
2. In GitHub **Actions → Attach release script → Run workflow**, choose **main** and run it. There is no version input. The workflow checks out `main`, reads `SCRIPT_VERSION`, validates the derived tag, and runs syntax checks, ShellCheck, and the test suite before publishing.
3. The workflow creates the matching tag and Latest release from the exact commit it checked, generates release notes, and uploads that commit's root `qbtupd.sh`. It uploads directly in the same run, so it does not depend on its own release creation triggering another workflow.
4. Wait for the whole run, including **Upload qbtupd.sh**, to succeed. Confirm that the release has a `qbtupd.sh` asset uploaded by `github-actions[bot]`. GitHub's source ZIP and tarball are separate downloads. You can edit the release notes afterward.

If the derived tag already points to a different commit, publication fails: bump `SCRIPT_VERSION` for a new release instead of moving a published tag. If the tag already points to the checked commit, rerunning can finish an interrupted publication or retry the upload. No script version or existing tag is rewritten by the workflow.

### Publishing through the release form

You can still use **Releases → Draft a new release**. Create a fresh tag matching the constant with a `v` prefix (for example, `v2.5` for `SCRIPT_VERSION="2.5"`) and target the checked `main` commit. For a stable release, mark it **Latest**, leave **Pre-release** unselected, and publish. The `release: published` workflow checks out that tag, verifies that it matches the constant, runs the checks, and attaches the script. A mismatch or missing/duplicate version declaration fails the job and skips upload.

Saving a draft, pushing a tag alone, or editing release notes does not trigger the publication workflow. Both publication paths use the script from the checked commit, never local version folders or later changes to `main`. The upload's `--clobber` option replaces an existing asset of the same name on retry.

### Verify the attached script

For a v2.5 release, run these commands from your repository checkout after the upload completes. Substitute the actual tag for future releases:

```bash
git fetch origin tag v2.5
verify_dir="$(mktemp -d)"
git show v2.5:qbtupd.sh > "$verify_dir/tagged-qbtupd.sh"
curl -fsSL https://github.com/TeraflopsBH/qbt-update-sh/releases/download/v2.5/qbtupd.sh -o "$verify_dir/qbtupd.sh"
cmp "$verify_dir/tagged-qbtupd.sh" "$verify_dir/qbtupd.sh"
bash scripts/check-release-version.sh v2.5 "$verify_dir/qbtupd.sh"
```

`cmp` should exit successfully with no output: the asset matches the tagged script byte-for-byte. The version check verifies that the downloaded constant matches the tag without executing the candidate. For a Latest release, the `/releases/latest/download/qbtupd.sh` link used in [Usage](#usage) should serve the same asset.

If the tagged script or its version is wrong, fix it through a new pull request and publish a new version. Keep published tags and their script contents unchanged so users get a consistent version.
