#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/Cantfirmed/niri-caelestia-shell.git"
DEFAULT_DIR="$HOME/.config/quickshell/niri-caelestia-shell"

info() { printf '\n:: %s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

if (( $# > 1 )); then
    die "Usage: $0 [checkout-directory]"
fi
command -v pacman >/dev/null || die "This installer requires Arch Linux or an Arch-based system with pacman."
(( EUID != 0 )) || die "Run this installer as your normal user, not root; sudo is used when needed."
command -v sudo >/dev/null || die "Install sudo and configure your user to use it before running this installer."

# When piped to bash, package managers must still be able to ask questions.
if [[ ! -t 0 ]] && ( : </dev/tty ) 2>/dev/null; then
    exec </dev/tty
fi

checkout_dir=
if [[ -n ${BASH_SOURCE[0]:-} && -f ${BASH_SOURCE[0]} ]]; then
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
    checkout_dir=$(cd -- "$script_dir/.." && pwd -P)
fi
if (( $# )); then
    install_dir=$1
elif [[ -n $checkout_dir && -f "$checkout_dir/shell.qml" && -f "$checkout_dir/CMakeLists.txt" && -f "$checkout_dir/PKGBUILD" ]]; then
    install_dir=$checkout_dir
else
    install_dir=$DEFAULT_DIR
fi

info "Installing Git and AUR build prerequisites"
sudo pacman -S --needed base-devel git

if [[ -e "$install_dir" || -L "$install_dir" ]]; then
    [[ -f "$install_dir/shell.qml" && -f "$install_dir/CMakeLists.txt" && -f "$install_dir/PKGBUILD" ]] ||
        die "$install_dir already exists and is not a shell checkout; choose another directory."
    info "Using existing checkout at $install_dir without updating it"
else
    info "Cloning shell to $install_dir"
    mkdir -p -- "$(dirname -- "$install_dir")"
    git clone -- "$REPO_URL" "$install_dir"
fi
install_dir=$(cd -- "$install_dir" && pwd -P)

if command -v paru >/dev/null; then
    aur_helper=paru
elif command -v yay >/dev/null; then
    aur_helper=yay
else
    info "Neither paru nor yay is installed; bootstrapping paru from the AUR"
    workdir=$(mktemp -d)
    trap 'rm -rf -- "$workdir"' EXIT
    git clone https://aur.archlinux.org/paru.git "$workdir/paru"
    (cd "$workdir/paru" && makepkg -si)
    command -v paru >/dev/null || die "paru was not found after installation."
    aur_helper=paru
fi

# Preserve an existing compatible compositor, including Biri's niri binary.
compositor_packages=()
if ! command -v niri >/dev/null; then
    compositor_packages+=(niri)
fi

# Matches the runtime and build dependencies in the repository's metapackage.
# The helper resolves official packages as well as AUR packages and prompts for review.
info "Installing shell dependencies with $aur_helper"
"$aur_helper" -S --needed \
    quickshell-git caelestia-cli "${compositor_packages[@]}" \
    cmake ninja pkgconf gcc qt6-base qt6-declarative qt6-shadertools qt6-m3shapes-git \
    wl-clipboard cliphist brightnessctl ddcutil gpu-screen-recorder app2unit \
    networkmanager lm_sensors libqalculate swappy fish bash \
    pipewire wireplumber libcava aubio fftw \
    python python-pip jq libnotify libxml2 \
    ttf-rubik-vf ttf-material-symbols-variable-git ttf-cascadia-code-nerd

info "Installing calendar support"
bash "$install_dir/scripts/install-calendar.sh"

info "Configuring and building the local QML plugin"
cmake -S "$install_dir" -B "$install_dir/build" -DCMAKE_BUILD_TYPE=Release
cmake --build "$install_dir/build"

printf '\nInstallation complete. No Niri or Caelestia configuration was changed.\n'
printf 'In an existing Niri session, start one shell instance with:\n\n'
printf '  cd %q\n' "$install_dir"
printf '  export QML_IMPORT_PATH="$PWD/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"\n'
printf '  export QML2_IMPORT_PATH="$PWD/build/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"\n'
printf '  export LD_LIBRARY_PATH="$PWD/build/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"\n'
printf '  qs -p "$PWD/shell.qml"\n\n'
printf 'Keep the terminal open while testing; do not start a second shell instance.\n'
printf 'For autostart, add these environment paths and the command to your own Niri config.\n'
printf 'Review and adapt niri/caelestia.kdl for bindings; bundled Niri files contain machine-specific settings.\n'
printf 'Optional tools such as matugen, kitty and wl-mirror are not installed.\n'
