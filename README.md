# Workstation installers

Run these scripts only on a machine you intend to provision. They install
packages and build software; they are not configuration backups.

## Developer workstation

```sh
sudo bash dev-workstation-config.sh
sudo env GO_VERSION=1.25.1 bash dev-workstation-config.sh
```

Supports Fedora and Ubuntu on x86-64 and ARM64, targeting the user with UID 1000.
Go defaults to the latest stable release; `GO_VERSION` accepts `latest`, an exact
release such as `1.25.1`, or the equivalent `go1.25.1`.

The script installs:

- Build dependencies, Podman with `podman-compose`, Syncthing, and ClamAV with
  FreshClam signature updates.
- Rust stable, Alacritty, Neovim, FiraCode Nerd Font, and Cargo tools:
  Zoxide, ripgrep, fd, Starship, bat, just, lsd, and McFly.
- Go, lazygit, fzf, cobra-cli, kubectl, and Helm.

Go SDKs are installed side by side under `/usr/local/lib/go`. The selected
`go`/`gofmt` and installed Go tools are exposed in `/usr/local/bin`. Downloads of
Go, kubectl and Helm are checked against upstream SHA-256 checksums.
No Go version manager is installed. Rustup does not modify shell profiles;
the separate configuration setup must make `~/.cargo/bin` available on PATH.

kubectl and Helm default to their latest stable releases. Set `KUBECTL_VERSION`
and/or `HELM_VERSION` to exact upstream tags such as `v1.37.0` and `v4.3.1` to pin
them. Keep kubectl within one minor version of the target Kubernetes cluster.
Alacritty and Neovim track upstream `master`; Cargo and Go tools are not pinned.

Existing Docker packages, services, containers and storage are left untouched.
This provisions Podman instead of Docker; it does not migrate running workloads.
Check Compose/API compatibility before migrating or removing Docker yourself.

FreshClam uses the distribution service, preserving an enabled/active Fedora
one-shot updater timer when present. It updates signatures, not scan schedules
or on-access protection. If both Fedora updater mechanisms are enabled/active,
the installer stops and asks you to resolve the conflict. Syncthing is installed
without enabling synchronization or importing its configuration.

Personal application settings, shell aliases/integrations, terminal themes, and
GNOME extension settings belong in the separate configuration repository.
Ubuntu Dock is no longer removed as part of application installation.

## Flatpak applications

```sh
sudo bash flatpak.sh
```

Supports Fedora and Ubuntu. Preserves the existing per-user Flathub installation
scope for UID 1000; existing system installations are not migrated or removed.
The installer includes the original nine apps plus Xournal++, Proton VPN,
Remnants of the Precursors, Morphosis, Element, FreeTube, Obsidian, Dev Toolbox,
Keypunch, Deluge, Gaphor, GIMP, qBittorrent, and VLC.

Extension Manager is installed, but extensions and their settings are managed
separately.

## Validation

```sh
for script in dev-workstation-config.sh flatpak.sh; do bash -n "$script" || exit; done
python3 -B -m unittest discover -s tests -v
```

Tests replace privileged commands and downloads with local fixtures; they do not
install software or modify the host.
