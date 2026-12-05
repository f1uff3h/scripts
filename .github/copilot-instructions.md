# Copilot instructions

## Validation

Run from the repository root on Linux:

```bash
# Syntax-check each installer separately.
for script in ./*.sh; do bash -n "$script" || exit; done

# Full mocked installer suite.
python3 -B -m unittest discover -s tests -v

# One test by method name.
python3 -B tests/test_installers.py InstallerTests.test_fedora_latest_and_rerun -v
```

Use the mocked tests, not `sudo bash <installer>`, for development validation. The real entry points install packages, change services, or mount filesystems. The test harness runs copies of the workstation and Flatpak installers against temporary paths and fixtures. It records privileged calls and syntax-checks the Bash passed through `sudo` heredocs without executing it. If an installer starts calling a new mutating command or endpoint, update the dispatcher and fixtures before running the suite.

## Architecture

- [The workstation installer](../dev-workstation-config.sh) and [the Flatpak installer](../flatpak.sh) are independent entry points. Both use `/etc/os-release` to select Fedora or Ubuntu and target the account with UID 1000. System package installation runs as root; user builds, Cargo installs and Flathub operations run as the target user with `sudo -H -u`. Workstation downloads support x86-64 and ARM64.
- [The Flatpak app installer](../flatpak.sh) adds Flathub and installs apps with `--user`; it does not migrate system installs. [The backup installer](../flatpak-backup.sh) is separate: it generates `~/bin/flatback.sh` and an hourly systemd timer. It uses `NFS_SHARE` to back up app data and overrides. Restore copies those back but does not reinstall the apps listed in `apps.list`.
- [The Arch post-install script](../arch_postinstall.sh) is a separate, machine-specific path for NFS mounts, desktop autostart, dotfiles checkout and hardware setup. It is not a Fedora/Ubuntu installer branch.

## Repository conventions

- Keep personal settings in the separate configuration repository. The Fedora/Ubuntu installers may install Alacritty, Rustup and Extension Manager, but should not populate personal themes, edit shell profiles or aliases, or apply GNOME extension settings.
- The Fedora/Ubuntu scripts use Bash strict mode and the tagged Codeberg handler library for root checks, error handling and `log` messages. The Arch and backup scripts use a different handler URL on a branch; do not assume the same helper version across entry points.
- Provision Podman and Compose without removing Docker packages, stopping existing Docker services or deleting Docker storage. Leave Syncthing configuration and activation separate. Use the packaged FreshClam updater and preserve a single update mechanism on Fedora; signature updates are not scan scheduling.
- `GO_VERSION` defaults to latest stable and accepts an exact release. Keep SDKs side by side under `/usr/local/lib/go`, select the active `go` and `gofmt` via `/usr/local/bin` symlinks, and use an explicit `GOBIN` so CLIs do not depend on the SDK directory. Keep upstream SHA-256 verification before extracting Go or Helm archives or installing kubectl. See [README.md](../README.md) for version overrides and installation usage.
- When changing the Flatpak app list, update the expected app IDs in [the installer tests](../tests/test_installers.py) as well: the suite checks exact membership, count and the per-user scope on both distributions.
