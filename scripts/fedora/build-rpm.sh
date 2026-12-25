#!/bin/sh
# Makes the Cão Pirento Files (caopirento-files) RPMs from this checkout: the source tarball (git archive of HEAD), a tarball of a cargo cache holding every
# crate in Cargo.lock (so the RPM builds offline), then rpmbuild. The RPMs end up in dist/fedora/.
# Usage: scripts/fedora/build-rpm.sh [--srpm-only | --prebuilt]
#   --prebuilt  packages the programs already in target/release (from `cargo build --release -p rf-app --bin rustyfiles
#               --bin directlook`) instead of compiling them again in rpmbuild: compiling rf-app takes about 4.5 GB of RAM
#               plus 5 GB of swap, which a machine with 8 GB and Fedora's zram swap does not always have.
# RF_JOBS=<n> sets how many crates compile at once (default 2: each can take 2 GB or more; raise it with more RAM).
set -eu

# Run inside a systemd scope capped at RF_MEMORY_MAX of RAM (60% by default) and RF_SWAP_MAX of swap (2G), so if the build
# runs out of memory the kernel stops the build, not the desktop (GNOME had closed other applications to make room). Swap
# needs its own cap: Fedora's swap is zram, kept in RAM too, and with RAM alone capped the build still filled the machine.
if [ -z "${RF_IN_SCOPE:-}" ] && command -v systemd-run >/dev/null 2>&1; then
    exec systemd-run --user --scope --quiet -p MemoryMax="${RF_MEMORY_MAX:-60%}" -p MemorySwapMax="${RF_SWAP_MAX:-2G}" \
        -E RF_IN_SCOPE=1 -- "$0" "$@"
fi

mode=-ba
prebuilt=0
case "${1:-}" in
    --srpm-only) mode=-bs ;;
    --prebuilt) prebuilt=1; mode=-bb ;;  # no source RPM: it would hold no crates to compile with
    "") ;;
    *) echo "usage: $0 [--srpm-only | --prebuilt]" >&2; exit 2 ;;
esac

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"

# "1.3.1-beta.1" in Cargo.toml -> "1.3.1~beta.1" (RPM versions cannot hold "-", and "~" sorts before the final release).
cargo_version=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -n1)
version=$(printf '%s' "$cargo_version" | tr '-' '~')
name=caopirento-files
out="$root/dist/fedora"
# On disk, not in /tmp: Fedora mounts /tmp as tmpfs (in RAM, half of it), and a release build of the app takes about 7 GB
# ("No space left on device" halfway through rpmbuild on a 8 GB machine).
mkdir -p "$out"
work=$(mktemp -d "$root/dist/.rpm-work.XXXXXX")
trap 'rm -rf "$work"' EXIT

if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    echo "warning: uncommitted changes are not in the RPM (it is built from HEAD)" >&2
fi

mkdir -p "$out" "$work/SOURCES" "$work/vendor"

echo "== source tarball ($name-$version)"
git archive --format=tar.gz --prefix="$name-$version/" -o "$work/SOURCES/$name-$version.tar.gz" HEAD

if [ "$prebuilt" = 1 ]; then
    for bin in rustyfiles directlook; do
        if [ ! -x "target/release/$bin" ]; then
            echo "target/release/$bin is missing: run cargo build --release -p rf-app --bin rustyfiles --bin directlook" >&2
            exit 1
        fi
    done
    # The programs must be newer than the last commit that changed code, or the RPM would hold an older rustyfiles.
    code_time=$(git log -1 --format=%ct -- crates Cargo.toml Cargo.lock)
    for bin in rustyfiles directlook; do
        if [ "$(stat -c %Y "target/release/$bin")" -lt "$code_time" ]; then
            echo "target/release/$bin is older than the last code commit: build it again first" >&2
            exit 1
        fi
    done
    echo "== packaging the programs in target/release (no compiling)"
    mkdir -p "$work/vendor/cargo-home"
    tar -cJf "$work/SOURCES/$name-$version-vendor.tar.xz" -C "$work/vendor" cargo-home
else
echo "== fetching crates (needs network once)"
# Not `cargo vendor`: it refuses this lockfile, which has wasm_thread 0.3.3 both from crates.io and from Zed's git
# ("found duplicate version of package vendored from two sources"). A cargo cache of its own (CARGO_HOME) holds both,
# and `cargo build --offline` reads it. Only this machine's target is fetched, and the unpacked sources are left out
# (cargo unpacks them again from the .crate files).
git archive --format=tar HEAD | tar -x -C "$work/vendor"
(
    cd "$work/vendor"
    CARGO_HOME="$work/vendor/cargo-home" cargo fetch --locked --target "$(uname -m)-unknown-linux-gnu"
    tar -cJf "$work/SOURCES/$name-$version-vendor.tar.xz" --exclude=cargo-home/registry/src cargo-home
)
fi

echo "== rpmbuild"
target_dir="$root/dist/target"
[ "$prebuilt" = 1 ] && target_dir="$root/target"
rpmbuild "$mode" \
    --define "_topdir $work/rpmbuild" \
    --define "_sourcedir $work/SOURCES" \
    --define "rf_version $version" \
    --define "_smp_ncpus_max ${RF_JOBS:-2}" \
    --define "rf_target_dir $target_dir" \
    --define "rf_prebuilt $prebuilt" \
    packaging/fedora/caopirento-files.spec

find "$work/rpmbuild/RPMS" "$work/rpmbuild/SRPMS" -name '*.rpm' -exec cp {} "$out/" \; 2>/dev/null || true
echo "== done:"
ls -1 "$out"
echo "Install with: sudo dnf install $out/$name-$version-*.$(uname -m).rpm"
