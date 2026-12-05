#!/bin/bash
set -Eeuo pipefail

handlers=$(curl -fsSL https://codeberg.org/f1uff3h/bash/raw/tag/v0.0.7/handlers.sh)
source /dev/stdin <<<"$handlers"

handle_root
handle_errors

cat <<EOT
  ███                      █████              ████  ████                    
 ░░░                      ░░███              ░░███ ░░███                    
 ████  ████████    █████  ███████    ██████   ░███  ░███                    
░░███ ░░███░░███  ███░░  ░░░███░    ░░░░░███  ░███  ░███                    
 ░███  ░███ ░███ ░░█████   ░███      ███████  ░███  ░███                    
 ░███  ░███ ░███  ░░░░███  ░███ ███ ███░░███  ░███  ░███                    
 █████ ████ █████ ██████   ░░█████ ░░████████ █████ █████                   
░░░░░ ░░░░ ░░░░░ ░░░░░░     ░░░░░   ░░░░░░░░ ░░░░░ ░░░░░                    
                                                                            
                                                                            
                                                                            
    ██████  ████             █████                        █████             
   ███░░███░░███            ░░███                        ░░███              
  ░███ ░░░  ░███   ██████   ███████   ████████   ██████   ░███ █████  █████ 
 ███████    ░███  ░░░░░███ ░░░███░   ░░███░░███ ░░░░░███  ░███░░███  ███░░  
░░░███░     ░███   ███████   ░███     ░███ ░███  ███████  ░██████░  ░░█████ 
  ░███      ░███  ███░░███   ░███ ███ ░███ ░███ ███░░███  ░███░░███  ░░░░███
  █████     █████░░████████  ░░█████  ░███████ ░░████████ ████ █████ ██████ 
 ░░░░░     ░░░░░  ░░░░░░░░    ░░░░░   ░███░░░   ░░░░░░░░ ░░░░ ░░░░░ ░░░░░░  
                                      ░███                                  
                                      █████                                 
                                     ░░░░░                                  
EOT

log info "Detecting OS"
if [ -f /etc/os-release ]; then
  source /etc/os-release
else
  log error "OS detection failed"
  exit 1
fi

log info "OS detected: $ID"

case $ID in
fedora)
  log info "Installing flatpak"
  dnf install -y flatpak
  ;;
ubuntu)
  log info "Installing flatpak"
  apt-get install -y flatpak gnome-software-plugin-flatpak
  ;;
*)
  log error "OS $ID is not supported"
  exit 1
  ;;
esac

userName=$(id -un 1000)

log info "Adding flathub remote"
sudo -H -u "${userName}" flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

log info "Installing flatpaks"
sudo -H -u "${userName}" flatpak install -y --user flathub \
  com.github.tchx84.Flatseal \
  ca.desrt.dconf-editor \
  com.bitwarden.desktop \
  com.brave.Browser \
  com.jgraph.drawio.desktop \
  com.mattjakeman.ExtensionManager \
  com.rustdesk.RustDesk \
  me.proton.Mail \
  org.localsend.localsend_app \
  com.github.xournalpp.xournalpp \
  com.protonvpn.www \
  com.remnantsoftheprecursors.ROTP \
  garden.jamie.Morphosis \
  im.riot.Riot \
  io.freetubeapp.FreeTube \
  me.iepure.devtoolbox \
  no.bragefuglseth.Keypunch \
  org.deluge_torrent.deluge \
  org.gaphor.Gaphor \
  org.gimp.GIMP \
  org.qbittorrent.qBittorrent \
  org.videolan.VLC
