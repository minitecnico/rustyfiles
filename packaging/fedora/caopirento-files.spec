# Cão Pirento Files for Fedora (a fork of rustyfiles, github.com/gelenmedya/rustyfiles, MIT).
# Build it with scripts/fedora/build-rpm.sh, which makes the two sources below from the checkout
# (the code, and a cargo cache with every crate from Cargo.lock, so %build needs no network: mock and COPR build offline).

# The release profile already strips the binaries (strip = true in Cargo.toml), so there is no debug info to split out.
%global debug_package %{nil}

# The version comes from Cargo.toml through build-rpm.sh ("1.3.1-beta.1" becomes "1.3.1~beta.1", which RPM sorts before 1.3.1).
%{!?rf_version: %global rf_version 0}

Name:           caopirento-files
Version:        %{rf_version}
Release:        1%{?dist}
Summary:        Cão Pirento Files, a fast file manager (fork of rustyfiles)
License:        MIT
URL:            https://github.com/minitecnico/rustyfiles
Source0:        %{name}-%{version}.tar.gz
Source1:        %{name}-%{version}-vendor.tar.xz

ExclusiveArch:  x86_64 aarch64

BuildRequires:  cargo >= 1.85
BuildRequires:  rust >= 1.85
BuildRequires:  gcc
BuildRequires:  gcc-c++
BuildRequires:  pkgconfig(xcb)
BuildRequires:  pkgconfig(xkbcommon)
BuildRequires:  pkgconfig(xkbcommon-x11)
BuildRequires:  pkgconfig(wayland-client)
BuildRequires:  pkgconfig(freetype2)
BuildRequires:  pkgconfig(fontconfig)
BuildRequires:  desktop-file-utils

# GPUI draws with Vulkan and loads the loader at run time (ash), so rpm cannot see it from the binary.
Requires:       vulkan-loader
Recommends:     mesa-vulkan-drivers
# The desktop helpers rf-linux calls when they are on $PATH (opening files, notifications).
Recommends:     xdg-utils
Recommends:     libnotify

%description
Cão Pirento Files is a fork of rustyfiles (https://github.com/gelenmedya/rustyfiles)
packaged for Fedora. It is a file manager with tabs, a preview pane (DirectLook), archives,
a converter and a media player, built in Rust on GPUI. The Linux port is a work
in progress: features that only exist on Windows are not available.

%prep
%autosetup -n %{name}-%{version}
# cargo-home/: the cargo cache build-rpm.sh filled with `cargo fetch`.
tar -xJf %{SOURCE1}

%build
%if 0%{?rf_prebuilt}
# build-rpm.sh --prebuilt: the programs were already built with cargo in rf_target_dir (a machine with 8 GB of RAM cannot
# always compile rf-app inside rpmbuild); nothing to compile here.
%else
export CARGO_HOME="$PWD/cargo-home"
# As many jobs as rpm allows (_smp_build_ncpus; build-rpm.sh caps it with _smp_ncpus_max): the app's big crates take 2 GB or
# more each, and every core at once ended in the kernel's OOM killer on an 8 GB machine. One program after the other: the
# second reuses every compiled crate and only links, instead of two large links side by side.
# build-rpm.sh passes rf_target_dir (dist/target) so a retry after a failure starts where it stopped, not from scratch.
export CARGO_TARGET_DIR="%{?rf_target_dir}%{!?rf_target_dir:$PWD/target}"
cargo build --release --locked --offline -j %{_smp_build_ncpus} -p rf-app --bin rustyfiles
cargo build --release --locked --offline -j %{_smp_build_ncpus} -p rf-app --bin directlook
%endif

%install
target="%{?rf_target_dir}%{!?rf_target_dir:$PWD/target}"
# Both programs in their own folder, with only the command in /usr/bin: the app starts DirectLook from the file named
# "directlook" next to its own executable (rf-app/src/look/ipc.rs, exe()), and current_exe() follows the symlink there.
install -Dm0755 "$target/release/rustyfiles" %{buildroot}%{_libexecdir}/%{name}/%{name}
install -Dm0755 "$target/release/directlook" %{buildroot}%{_libexecdir}/%{name}/directlook
install -d %{buildroot}%{_bindir}
ln -s ../libexec/%{name}/%{name} %{buildroot}%{_bindir}/%{name}

install -Dm0644 crates/rf-app/assets/rustyfiles.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/com.rustyfiles.linux.svg
install -Dm0644 crates/rf-app/assets/rustyfiles.png %{buildroot}%{_datadir}/icons/hicolor/256x256/apps/com.rustyfiles.linux.png
install -Dm0644 crates/rf-app/assets/directlook.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/com.rustyfiles.directlook.svg

desktop-file-install --dir=%{buildroot}%{_datadir}/applications packaging/linux/com.rustyfiles.linux.desktop
desktop-file-install --dir=%{buildroot}%{_datadir}/applications packaging/linux/com.rustyfiles.directlook.desktop

%check
desktop-file-validate %{buildroot}%{_datadir}/applications/com.rustyfiles.linux.desktop
desktop-file-validate %{buildroot}%{_datadir}/applications/com.rustyfiles.directlook.desktop

%files
%license LICENSE
%doc README.md
%{_bindir}/%{name}
%{_libexecdir}/%{name}/
%{_datadir}/applications/com.rustyfiles.linux.desktop
%{_datadir}/applications/com.rustyfiles.directlook.desktop
%{_datadir}/icons/hicolor/scalable/apps/com.rustyfiles.linux.svg
%{_datadir}/icons/hicolor/256x256/apps/com.rustyfiles.linux.png
%{_datadir}/icons/hicolor/scalable/apps/com.rustyfiles.directlook.svg

%changelog
* Fri Dec 18 2026 rustyfiles contributors - %{rf_version}-1
- Fedora package of the Linux port, named Cão Pirento Files
