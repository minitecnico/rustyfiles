# Cão Pirento Files on Fedora

Cão Pirento Files (package and command `caopirento-files`) is this fork of
[rustyfiles](https://github.com/gelenmedya/rustyfiles) packaged for Fedora. Only the package, the command and the
name in the applications menu are new: inside the window the program still says rustyfiles, its settings are in
`~/.config/rustyfiles`, and the window keeps rustyfiles' id (`com.rustyfiles.linux`), so its desktop entry and icon
keep that name too.

The Linux port (`crates/rf-linux`) is a work in progress: what only exists on Windows (HyperGlass, the Dock,
the taskbar, replacing Explorer) is not there. These steps build it on Fedora (tested on Fedora 45, x86_64,
GNOME on Wayland) and package it as an RPM.

## 1. Build dependencies

```sh
scripts/fedora/install-deps.sh
```

It runs `sudo dnf install` for the compiler, Rust, and the development files GPUI needs
(xcb, xkbcommon, Wayland, freetype, fontconfig), plus the Vulkan loader and Mesa's Vulkan drivers it
draws with, and `rpm-build` for step 3. A Rust from rustup works as well as Fedora's `rust` package.

## 2. Build and run from the checkout

```sh
cargo build --release -p rf-app --bin rustyfiles --bin directlook
RUSTYFILES_CONFIG_DIR=$(mktemp -d) RUSTYFILES_MULTI_INSTANCE=1 target/release/rustyfiles ~/Documents
```

`RUSTYFILES_CONFIG_DIR` keeps a trial run away from your real settings.

## 3. Make and install an RPM

```sh
scripts/fedora/build-rpm.sh
sudo dnf install dist/fedora/caopirento-files-*.x86_64.rpm
caopirento-files ~/Documents   # or open Cão Pirento Files from the applications menu
```

It compiles two crates at a time, in a systemd scope with a memory cap, so running out of memory stops the build and
not your other applications. The work folder (about 7 GB) is in `dist/`, not in `/tmp`, which Fedora keeps in RAM, and
the compiled crates stay in `dist/target`, so running it again only compiles what changed (delete that folder to get
the space back).

**8 GB of RAM or less:** compiling `rf-app` takes about 4.5 GB of RAM plus 5 GB of swap, and Fedora's swap (zram) is
kept in RAM too, so the build can be stopped for lack of memory. Then build the programs with cargo (step 2), when
little else is open, and package them without compiling again:

```sh
scripts/fedora/build-rpm.sh --prebuilt
```

Or give the machine swap on disk once (16 GB here), used after zram fills up:

```sh
sudo btrfs subvolume create /var/swap   # its own subvolume: btrfs refuses a swap file in one that is snapshotted
sudo btrfs filesystem mkswapfile --size 16G /var/swap/swapfile   # on ext4: fallocate -l 16G + chmod 600 + mkswap
sudo swapon --priority 10 /var/swap/swapfile
echo '/var/swap/swapfile none swap defaults,pri=10 0 0' | sudo tee -a /etc/fstab
```

The script packs `HEAD` with `git archive` (commit first: uncommitted changes are left out), downloads every
crate in `Cargo.lock` into a cargo cache of its own with `cargo fetch` (the only step that needs the network) and runs `rpmbuild` with
[packaging/fedora/caopirento-files.spec](../packaging/fedora/caopirento-files.spec). The RPM installs:

| File | |
|---|---|
| `/usr/bin/caopirento-files` | the command (a link to the program) |
| `/usr/libexec/caopirento-files/` | the program and DirectLook, which it starts from the same folder |
| `/usr/share/applications/com.rustyfiles.linux.desktop` | the launcher entry; its name is the window's app id, so the dock shows the right icon |
| `/usr/share/icons/hicolor/.../com.rustyfiles.linux.*` | the icon |

Because the crates travel with it, the source RPM (`scripts/fedora/build-rpm.sh --srpm-only`) also builds in
`mock` and on COPR, which have no network.

To make Cão Pirento Files the default for folders: `xdg-mime default com.rustyfiles.linux.desktop inode/directory`
(undo with `xdg-mime default org.gnome.Nautilus.desktop inode/directory`).

## Remove

```sh
sudo dnf remove caopirento-files
```
