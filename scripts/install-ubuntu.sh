#!/usr/bin/env bash
# Installs a self-contained toolchain under ~/.local/share/niri-caelestia.
# Run as the desktop user, not root. Existing shell/Niri configuration is untouched.
set -euo pipefail

repo=https://github.com/Cantfirmed/niri-caelestia-shell.git
checkout=${1:-"$HOME/.config/quickshell/niri-caelestia-shell"}
prefix="$HOME/.local/share/niri-caelestia"
qt_version=6.11.3
qt="$prefix/qt/$qt_version/gcc_64"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

die() { printf 'install-ubuntu: %s\n' "$*" >&2; exit 1; }
log() { printf '\n==> %s\n' "$*"; }
clone() { git clone --depth 1 "$1" "$2"; }

[ "$(id -u)" -ne 0 ] || die 'Run this as your normal user; sudo is used for apt.'
[ -r /etc/os-release ] || die 'Cannot identify this operating system.'
. /etc/os-release
[ "${ID:-}" = ubuntu ] || die 'This installer requires Ubuntu.'
case "${VERSION_ID:-}" in
    24.04|24.10|25.04|25.10|26.04|26.10) ;;
    *) die 'Targeted Ubuntu releases are 24.04 through 26.10; other releases have not been assessed.' ;;
esac
[ "$(uname -m)" = x86_64 ] || die 'The downloaded Qt desktop toolchain currently supports x86_64 only.'
command -v sudo >/dev/null || die 'sudo is required.'

log 'Installing build and desktop dependencies (Universe must be enabled)'
sudo apt-get update
sudo apt-get install -y build-essential git curl ca-certificates cmake ninja-build \
    pkgconf python3 python3-venv autoconf automake libtool meson hwdata \
    clang libudev-dev libgbm-dev libxkbcommon-dev libegl1-mesa-dev \
    libwayland-dev wayland-protocols libinput-dev libdbus-1-dev libsystemd-dev \
    libseat-dev libpipewire-0.3-dev libpango1.0-dev libpixman-1-dev \
    libdrm-dev libxcb1-dev libvulkan-dev libpam0g-dev libpolkit-agent-1-dev \
    libjemalloc-dev libcli11-dev libglib2.0-dev libunwind-dev \
    libqalculate-dev libaubio-dev libsensors-dev libfftw3-dev libiniparser-dev \
    libasound2-dev libpulse-dev libxkbcommon-x11-0 libxcb-cursor0 \
    libxcb-icccm4 libxcb-image0 libxcb-keysyms1 libxcb-render-util0 \
    libxcb-xinerama0 libxcb-xkb1 libxcb-randr0 libxcb-shape0 libxcb-sync1 \
    libxcb-xfixes0 libgl1 libfontconfig1 libfreetype6 fontconfig \
    pipewire wireplumber network-manager brightnessctl ddcutil wl-clipboard \
    jq fish xdg-desktop-portal-gtk breeze-icon-theme xz-utils

# Optional tools vary across Ubuntu releases.
for package in cliphist grim slurp swappy; do
    if apt-cache show "$package" >/dev/null 2>&1; then
        sudo apt-get install -y "$package"
    else
        printf 'Optional package unavailable: %s\n' "$package" >&2
    fi
done

log 'Installing shell fonts for the current user'
font_dir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/niri-caelestia"
mkdir -p "$font_dir"
google_fonts=97b86ff6f36da243cc5de16185f9e82eebec2970
material_icons=10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7
if [ ! -e "$font_dir/Rubik-VF.ttf" ]; then
    curl -fsSL --retry 3 "https://raw.githubusercontent.com/google/fonts/$google_fonts/ofl/rubik/Rubik%5Bwght%5D.ttf" -o "$work/Rubik-VF.ttf"
    cp -n "$work/Rubik-VF.ttf" "$font_dir/"
fi
if [ ! -e "$font_dir/MaterialSymbolsRounded-VF.ttf" ]; then
    curl -fsSL --retry 3 "https://raw.githubusercontent.com/google/material-design-icons/$material_icons/variablefont/MaterialSymbolsRounded%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf" -o "$work/MaterialSymbolsRounded-VF.ttf"
    cp -n "$work/MaterialSymbolsRounded-VF.ttf" "$font_dir/"
fi
for family in JetBrainsMono CascadiaCode; do
    if [ ! -f "$font_dir/$family/.complete" ]; then
        mkdir -p "$work/$family" "$font_dir/$family"
        curl -fsSL --retry 3 "https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/$family.tar.xz" -o "$work/$family.tar.xz"
        tar -xJf "$work/$family.tar.xz" -C "$work/$family" --wildcards '*.ttf'
        cp -n "$work/$family/"*.ttf "$font_dir/$family/"
        touch "$font_dir/$family/.complete"
    fi
done
fc-cache -f "$font_dir"

if [ -e "$checkout" ] || [ -L "$checkout" ]; then
    [ -f "$checkout/shell.qml" ] && [ -f "$checkout/CMakeLists.txt" ] || \
        die "Checkout path exists but is not a shell checkout: $checkout"
    log "Using existing checkout without updating it: $checkout"
else
    mkdir -p "$(dirname "$checkout")"
    clone "$repo" "$checkout"
fi
checkout=$(cd "$checkout" && pwd)
mkdir -p "$prefix"

log 'Installing calendar support'
bash "$checkout/scripts/install-calendar.sh"

# Download a matching Qt for both the plugin and Quickshell.
if [ ! -f "$qt/lib/cmake/Qt6/Qt6Config.cmake" ] || [ ! -f "$qt/lib/cmake/Qt6ShaderTools/Qt6ShaderToolsConfig.cmake" ] || [ ! -f "$qt/lib/cmake/Qt6Location/Qt6LocationConfig.cmake" ]; then
    log "Downloading Qt $qt_version with aqtinstall"
    python3 -m venv "$work/aqt"
    "$work/aqt/bin/pip" install aqtinstall
    "$work/aqt/bin/aqt" install-qt -O "$prefix/qt" linux desktop "$qt_version" linux_gcc_64 -m qt5compat qtmultimedia qtshadertools qtimageformats qtlocation qtpositioning
fi
export CMAKE_PREFIX_PATH="$qt${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}"
export PKG_CONFIG_PATH="$prefix/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
export LD_LIBRARY_PATH="$qt/lib:$prefix/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

log 'Building libcava'
clone https://github.com/LukashonakV/cava.git "$work/cava"
(cd "$work/cava" && ./autogen.sh && ./configure --prefix="$prefix" --libdir="$prefix/lib" && make -j"$(nproc)" && make install)

log 'Building M3Shapes'
clone https://github.com/soramanew/m3shapes.git "$work/m3shapes"
cmake -S "$work/m3shapes" -B "$work/m3shapes-build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_INSTALL_LIBDIR=lib
cmake --build "$work/m3shapes-build" --parallel
cmake --install "$work/m3shapes-build"

log 'Building Quickshell against the same Qt'
clone https://github.com/quickshell-mirror/quickshell.git "$work/quickshell"
# These patches prevent window teardown crashes; never build without them.
for patch in "$checkout"/patches/quickshell/*.patch; do
    [ -f "$patch" ] || die 'Required Quickshell teardown patches are missing.'
    git -C "$work/quickshell" apply --recount "$patch" ||
        die "Quickshell patch failed: $patch. The upstream source may have changed."
done
cmake -S "$work/quickshell" -B "$work/quickshell-build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" \
    -DCMAKE_INSTALL_LIBDIR=lib -DNO_PCH=ON -DFRAME_POINTERS=ON -DVENDOR_CPPTRACE=ON \
    -DWaylandScanner_EXECUTABLE=/usr/bin/wayland-scanner -DDISTRIBUTOR='local Ubuntu build'
cmake --build "$work/quickshell-build" --parallel
cmake --install "$work/quickshell-build"

if ! command -v niri >/dev/null 2>&1 && [ ! -x "$prefix/bin/niri" ]; then
    log 'Building Niri and libdisplay-info'
    clone https://gitlab.freedesktop.org/emersion/libdisplay-info.git "$work/display-info"
    # Niri's current Cargo.lock requires the 0.3 API.
    git -C "$work/display-info" fetch --depth 1 origin tag 0.3.0
    git -C "$work/display-info" checkout --detach 0.3.0
    meson setup "$work/display-info-build" "$work/display-info" --prefix="$prefix" --libdir=lib --buildtype=release
    meson compile -C "$work/display-info-build"
    meson install -C "$work/display-info-build"
    clone https://github.com/niri-wm/niri.git "$work/niri"
    # Keep Rust and Cargo isolated from any existing user toolchain.
    export RUSTUP_HOME="$prefix/rustup" CARGO_HOME="$prefix/cargo"
    export PATH="$CARGO_HOME/bin:$PATH"
    curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs -o "$work/rustup-init.sh"
    sh "$work/rustup-init.sh" -y --profile minimal --no-modify-path
    "$CARGO_HOME/bin/cargo" build --manifest-path "$work/niri/Cargo.toml" --release --locked
    mkdir -p "$prefix/bin"
    install -m 755 "$work/niri/target/release/niri" "$prefix/bin/niri"
    printf 'Niri was installed privately; start it from a TTY with the command below.\n'
fi

log 'Building the shell plugin'
cmake --fresh -S "$checkout" -B "$checkout/build" -DCMAKE_BUILD_TYPE=Release
cmake --build "$checkout/build" --parallel 2

printf '\nInstallation complete. No Niri, shell, PAM, or startup configuration was changed.\n'
printf 'In a Niri Wayland session, launch the shell with:\n\n'
printf '  env QS_ICON_THEME="${QS_ICON_THEME:-breeze}" PATH=%q:"$PATH" QML_IMPORT_PATH=%q:"${QML_IMPORT_PATH:-}" QML2_IMPORT_PATH=%q:"${QML2_IMPORT_PATH:-}" LD_LIBRARY_PATH=%q:"${LD_LIBRARY_PATH:-}" %q -p %q\n' \
    "$prefix/bin" "$checkout/build/qml:$prefix/lib/qt6/qml" "$checkout/build/qml:$prefix/lib/qt6/qml" \
    "$qt/lib:$prefix/lib:$checkout/build/lib" "$prefix/bin/quickshell" "$checkout/shell.qml"
if [ -x "$prefix/bin/niri" ]; then
    printf '\nFrom a TTY, start the private Niri build with:\n  env LD_LIBRARY_PATH=%q:"${LD_LIBRARY_PATH:-}" %q --session\n' "$prefix/lib" "$prefix/bin/niri"
    printf 'This does not register a display-manager session or install Niri systemd units.\n'
fi
printf '\nReview the bundled Niri examples before merging bindings or startup commands.\n'
printf 'Shell fonts are installed per-user; the launch command defaults to the Breeze icon theme.\n'
printf 'Set QS_ICON_THEME to use another installed icon theme.\n'
printf 'Matugen and some optional screenshot/recording utilities require separate installation.\n'
printf 'Lock-screen authentication may require an appropriate PAM policy.\n'
printf 'Ubuntu 24.04 through 26.10 on x86_64 are targeted; Kubuntu 26.10 has been build-tested.\n'
printf 'Source builds and Qt downloads depend on upstream availability.\n'
