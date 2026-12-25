#!/bin/sh
# Installs what building rustyfiles needs on Fedora (the dnf names of the packages the Ubuntu CI job installs with apt,
# plus Wayland and the Vulkan loader GPUI draws with). Run it once; it asks for your password through sudo.
set -eu

sudo dnf install -y \
    gcc gcc-c++ make pkgconf-pkg-config git \
    cargo rust \
    libxcb-devel libxkbcommon-devel libxkbcommon-x11-devel \
    wayland-devel freetype-devel fontconfig-devel \
    vulkan-loader mesa-vulkan-drivers \
    rpm-build rpmdevtools desktop-file-utils

echo "Done. Build with: cargo build --release -p rf-app --bin rustyfiles --bin directlook"
echo "Or make an RPM with: scripts/fedora/build-rpm.sh"
