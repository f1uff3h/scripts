#!/bin/bash
set -Eeuo pipefail

handlers=$(curl -fsSL https://codeberg.org/f1uff3h/bash/raw/tag/v0.0.7/handlers.sh)
source /dev/stdin <<<"$handlers"

handle_root
handle_errors

cat <<EOT
 ██████████                                                                                                               
░░███░░░░███                                                                                                              
 ░███   ░░███  ██████  █████ █████                                                                                        
 ░███    ░███ ███░░███░░███ ░░███                                                                                         
 ░███    ░███░███████  ░███  ░███                                                                                         
 ░███    ███ ░███░░░   ░░███ ███                                                                                          
 ██████████  ░░██████   ░░█████                                                                                           
░░░░░░░░░░    ░░░░░░     ░░░░░                                                                                            
                                                                                                                          
                                                                                                                          
                                                                                                                          
                                    █████               █████               █████     ███                                 
                                   ░░███               ░░███               ░░███     ░░░                                  
 █████ ███ █████  ██████  ████████  ░███ █████  █████  ███████    ██████   ███████   ████   ██████  ████████              
░░███ ░███░░███  ███░░███░░███░░███ ░███░░███  ███░░  ░░░███░    ░░░░░███ ░░░███░   ░░███  ███░░███░░███░░███             
 ░███ ░███ ░███ ░███ ░███ ░███ ░░░  ░██████░  ░░█████   ░███      ███████   ░███     ░███ ░███ ░███ ░███ ░███             
 ░░███████████  ░███ ░███ ░███      ░███░░███  ░░░░███  ░███ ███ ███░░███   ░███ ███ ░███ ░███ ░███ ░███ ░███             
  ░░████░████   ░░██████  █████     ████ █████ ██████   ░░█████ ░░████████  ░░█████  █████░░██████  ████ █████            
   ░░░░ ░░░░     ░░░░░░  ░░░░░     ░░░░ ░░░░░ ░░░░░░     ░░░░░   ░░░░░░░░    ░░░░░  ░░░░░  ░░░░░░  ░░░░ ░░░░░             
                                                                                                                          
                                                                                                                          
                                                                                                                          
                                 ██████   ███                                           █████     ███                     
                                ███░░███ ░░░                                           ░░███     ░░░                      
  ██████   ██████  ████████    ░███ ░░░  ████   ███████ █████ ████ ████████   ██████   ███████   ████   ██████  ████████  
 ███░░███ ███░░███░░███░░███  ███████   ░░███  ███░░███░░███ ░███ ░░███░░███ ░░░░░███ ░░░███░   ░░███  ███░░███░░███░░███ 
░███ ░░░ ░███ ░███ ░███ ░███ ░░░███░     ░███ ░███ ░███ ░███ ░███  ░███ ░░░   ███████   ░███     ░███ ░███ ░███ ░███ ░███ 
░███  ███░███ ░███ ░███ ░███   ░███      ░███ ░███ ░███ ░███ ░███  ░███      ███░░███   ░███ ███ ░███ ░███ ░███ ░███ ░███ 
░░██████ ░░██████  ████ █████  █████     █████░░███████ ░░████████ █████    ░░████████  ░░█████  █████░░██████  ████ █████
 ░░░░░░   ░░░░░░  ░░░░ ░░░░░  ░░░░░     ░░░░░  ░░░░░███  ░░░░░░░░ ░░░░░      ░░░░░░░░    ░░░░░  ░░░░░  ░░░░░░  ░░░░ ░░░░░ 
                                               ███ ░███                                                                   
                                              ░░██████                                                                    
                                               ░░░░░░                                                                     
EOT

log info "Detecting OS"
if [ -f /etc/os-release ]; then
  source /etc/os-release
else
  log error "OS detection failed"
  exit 1
fi

userName=$(id -un 1000)
userHome=$(getent passwd "$userName" | cut -d: -f6)
goVersion=${GO_VERSION:-latest}

if [[ "$goVersion" != latest && ! "$goVersion" =~ ^(go)?[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  log error "GO_VERSION must be latest or a release such as 1.25.1"
  exit 1
fi

case $(uname -m) in
x86_64) architecture=amd64 ;;
aarch64) architecture=arm64 ;;
*)
  log error "Unsupported architecture: $(uname -m)"
  exit 1
  ;;
esac

case $ID in
fedora)
  log info "Installing dependencies, Podman, Syncthing and ClamAV"
  dnf install -y git cmake make gcc-c++ pkgconf-pkg-config gettext freetype-devel fontconfig-devel libxcb-devel libxkbcommon-devel wl-clipboard openssl openssl-devel npm python3 curl tar gzip ncurses desktop-file-utils fontconfig podman podman-compose syncthing clamav clamav-freshclam
  ;;
ubuntu)
  log info "Installing dependencies, Podman, Syncthing and ClamAV"
  apt-get update
  apt-get install -y git cmake make g++ pkg-config libfreetype6-dev libfontconfig1-dev libxcb-xfixes0-dev libxkbcommon-dev python3 gettext libssl-dev fontconfig gcc wl-clipboard curl npm tar gzip ncurses-bin desktop-file-utils podman podman-compose syncthing clamav clamav-freshclam
  ;;
*)
  log error "OS $ID is not supported"
  exit 1
  ;;
esac

log info "Enabling automatic ClamAV signature updates"
if [ "$ID" = fedora ] && { systemctl is-enabled --quiet clamav-freshclam-once.timer || systemctl is-active --quiet clamav-freshclam-once.timer; }; then
  if systemctl is-enabled --quiet clamav-freshclam.service || systemctl is-active --quiet clamav-freshclam.service; then
    log error "Both FreshClam updater mechanisms are enabled or active; select a single updater before continuing"
    exit 1
  fi
  systemctl enable --now clamav-freshclam-once.timer
else
  systemctl enable --now clamav-freshclam.service
fi

log info "Installing rust"
sudo -H -u "${userName}" /bin/bash -e -o pipefail -- <<-EOT
	curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
	"${userHome}/.cargo/bin/rustup" update stable
EOT

log info "Creating ${userHome}/bin directory"
sudo -H -u "${userName}" mkdir -p "${userHome}/bin"

pushd "${userHome}/bin/"

log info "Building alacritty"
sudo -H -u "${userName}" /bin/bash -e -- <<-EOT
  if [ -d "${userHome}/bin/alacritty" ]; then
    pushd alacritty/
  else
    git clone https://github.com/alacritty/alacritty.git
    pushd alacritty/
  fi
  git fetch --tags --force
  latest=\$(git tag -l 'v[0-9]*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+\$' | sort -V | tail -n1)
  git switch --detach "\$latest"
	"${userHome}/.cargo/bin/cargo" +stable build --release
  popd
EOT

tic -xe alacritty,alacritty-direct "${userHome}/bin/alacritty/extra/alacritty.info"
infocmp alacritty
cp "${userHome}/bin/alacritty/target/release/alacritty" /usr/local/bin
cp "${userHome}/bin/alacritty/extra/logo/alacritty-term.svg" /usr/share/pixmaps/Alacritty.svg
desktop-file-install "${userHome}/bin/alacritty/extra/linux/Alacritty.desktop"
update-desktop-database

log info "Install rust tools"
sudo -H -u "${userName}" "${userHome}/.cargo/bin/cargo" +stable install zoxide ripgrep fd-find starship bat just lsd mcfly --locked

log info "Build neovim"
sudo -H -u "${userName}" /bin/bash -e -- <<-EOT
  if [ -d "${userHome}/bin/neovim" ]; then
    pushd neovim/
  else
    git clone https://github.com/neovim/neovim.git
    pushd neovim/
  fi
  git fetch --tags --force
  latest=\$(git tag -l 'v[0-9]*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+\$' | sort -V | tail -n1)
  git switch --detach "\$latest"
	make CMAKE_BUILD_TYPE=RelWithDebInfo
	popd
EOT

pushd neovim/
make install
popd

downloadDir=$(mktemp -d)
trap 'rm -rf -- "$downloadDir"' EXIT

download_verified() {
  local url=$1 checksum=$2 destination=$3
  curl -fsSL "$url" -o "$destination"
  printf '%s  %s\n' "$checksum" "$destination" | sha256sum --check
}

log info "Resolving Go ${goVersion}"
if [ "$goVersion" = latest ]; then
  goVersion=$(curl -fsSL 'https://go.dev/VERSION?m=text')
  goVersion=${goVersion%%$'\n'*}
else
  goVersion="go${goVersion#go}"
fi
if [[ ! "$goVersion" =~ ^go[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  log error "Invalid Go release version: ${goVersion}"
  exit 1
fi
goArchive="${goVersion}.linux-${architecture}.tar.gz"
# go.dev/dl/*.sha256 answers 200 with an HTML page; dl.google.com returns the bare digest or 404.
if ! goChecksum=$(curl -fsSL "https://dl.google.com/go/${goArchive}.sha256"); then
  log error "No Go release found for ${goVersion} on linux/${architecture}"
  exit 1
fi
if [[ ! "$goChecksum" =~ ^[a-f0-9]{64}$ ]]; then
  log error "Invalid Go release checksum"
  exit 1
fi

log info "Installing ${goVersion}"
goRoot="/usr/local/lib/go/${goVersion}"
if [ ! -d "$goRoot" ]; then
  download_verified "https://go.dev/dl/${goArchive}" "$goChecksum" "$downloadDir/go.tar.gz"
  tar -C "$downloadDir" -xzf "$downloadDir/go.tar.gz"
  install -d /usr/local/lib/go /usr/local/bin
  mv "$downloadDir/go" "$goRoot"
fi
"$goRoot/bin/go" version
ln -sfnT "$goRoot/bin/go" /usr/local/bin/go
ln -sfnT "$goRoot/bin/gofmt" /usr/local/bin/gofmt

log info "Installing go tools"
GOBIN=/usr/local/bin "$goRoot/bin/go" install github.com/jesseduffield/lazygit@latest
GOBIN=/usr/local/bin "$goRoot/bin/go" install github.com/junegunn/fzf@latest
GOBIN=/usr/local/bin "$goRoot/bin/go" install github.com/spf13/cobra-cli@latest

log info "Installing kubectl"
kubectlVersion=${KUBECTL_VERSION:-$(curl -fsSL https://dl.k8s.io/release/stable.txt)}
if [[ ! "$kubectlVersion" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  log error "Invalid kubectl version: ${kubectlVersion}"
  exit 1
fi
kubectlURL="https://dl.k8s.io/release/${kubectlVersion}/bin/linux/${architecture}/kubectl"
kubectlChecksum=$(curl -fsSL "${kubectlURL}.sha256")
download_verified "$kubectlURL" "$kubectlChecksum" "$downloadDir/kubectl"
install -m 755 "$downloadDir/kubectl" /usr/local/bin/kubectl

log info "Installing Helm"
helmVersion=${HELM_VERSION:-$(curl -fsSL https://api.github.com/repos/helm/helm/releases/latest | python3 -c 'import json, sys; print(json.load(sys.stdin)["tag_name"])')}
if [[ ! "$helmVersion" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  log error "Invalid Helm version: ${helmVersion}"
  exit 1
fi
helmURL="https://get.helm.sh/helm-${helmVersion}-linux-${architecture}.tar.gz"
helmChecksum=$(curl -fsSL "${helmURL}.sha256sum" | awk '{print $1}')
download_verified "$helmURL" "$helmChecksum" "$downloadDir/helm.tar.gz"
tar -C "$downloadDir" -xzf "$downloadDir/helm.tar.gz"
install -m 755 "$downloadDir/linux-${architecture}/helm" /usr/local/bin/helm

log info "Installing Nerd fonts"
sudo -H -u "${userName}" /bin/bash -e -- <<-EOT
	mkdir -p ~/.local/share/fonts
	pushd ~/.local/share/fonts
	curl -fL --output FiraCodeNerdFont-Regular.ttf https://github.com/ryanoasis/nerd-fonts/raw/HEAD/patched-fonts/FiraCode/Regular/FiraCodeNerdFont-Regular.ttf
	fc-cache
  popd
EOT

log info "Installing GNOME Shell extensions"
extensionsList="${userHome}/.config/gnome-extensions.txt"
sessionBus=/run/user/1000/bus
if [ ! -f "$extensionsList" ]; then
  log warning "No extension list at ${extensionsList}, skipping"
elif [ ! -S "$sessionBus" ]; then
  log warning "No session bus for ${userName}; log in to GNOME and re-run to install extensions"
else
  while read -r uuid; do
    [[ -z "$uuid" || "$uuid" == \#* ]] && continue
    if [[ ! "$uuid" =~ ^[A-Za-z0-9._-]+@[A-Za-z0-9._-]+$ ]]; then
      log warning "Invalid extension UUID: ${uuid}"
      continue
    fi
    if [ -d "${userHome}/.local/share/gnome-shell/extensions/${uuid}" ]; then
      log info "Extension ${uuid} already installed"
      continue
    fi
    # Same D-Bus call Extension Manager uses; GNOME Shell shows a confirmation dialog.
    if result=$(sudo -H -u "$userName" env DBUS_SESSION_BUS_ADDRESS="unix:path=${sessionBus}" \
      gdbus call --session --timeout 300 --dest org.gnome.Shell.Extensions \
      --object-path /org/gnome/Shell/Extensions \
      --method org.gnome.Shell.Extensions.InstallRemoteExtension "$uuid" </dev/null); then
      log info "Extension ${uuid}: ${result}"
    else
      log warning "Could not install extension ${uuid}"
    fi
  done <"$extensionsList"
fi

popd

log success "Dev workstation configured successfully"
