#!/bin/sh
# Replace the cross-spawn that npm bundles with a fixed release.
#
#   patch-npm-cross-spawn.sh <cross-spawn tarball> <minimum fixed version>
#
# npm 10 (shipped with Node.js 22) bundles cross-spawn 7.0.6 for foreground-child,
# and no npm 10 release carries the fix for CVE-2026-137197 and CVE-2026-137199
# (command injection on Windows). npm 11 dropped the package but is a major upgrade.
# Only the package's own files are replaced; its nested node_modules stay as npm
# shipped them. Run this after the last step that installs or upgrades nodejs.
set -eu

tarball=$1
minimum=$2
root=$(npm root -g)
target="$root/npm/node_modules/cross-spawn"

version_of() {
    node -p 'require(process.argv[1] + "/package.json").version' "$1"
}

# 0 when version $1 is at least version $2 (plain x.y.z).
at_least() {
    node -e '
        const [a, b] = process.argv.slice(1).map((v) => v.split(".").map(Number));
        for (let i = 0; i < 3; i += 1) {
            if (a[i] !== b[i]) process.exit(a[i] > b[i] ? 0 : 1);
        }
    ' "$1" "$2"
}

if [ -f "$target/package.json" ]; then
    current=$(version_of "$target")
    if at_least "$current" "$minimum"; then
        echo "npm already bundles cross-spawn $current"
    else
        stage=$(mktemp -d)
        tar -xzf "$tarball" -C "$stage" --strip-components=1 --no-same-owner
        new=$(version_of "$stage")
        if [ "${new%%.*}" != "${current%%.*}" ]; then
            echo "cross-spawn $new is not the same major version as the bundled $current" >&2
            exit 1
        fi
        find "$target" -mindepth 1 -maxdepth 1 ! -name node_modules -exec rm -rf {} +
        cp -R "$stage"/. "$target"/
        rm -rf "$stage"
        chown -R root:root "$target"
        chmod -R u=rwX,go=rX "$target"
        echo "npm cross-spawn $current -> $new"
    fi
else
    echo "npm does not bundle cross-spawn at $target"
fi

# Every copy under the global node_modules must be fixed, wherever npm keeps it.
status=0
for manifest in $(find "$root" -type f -path '*/node_modules/cross-spawn/package.json'); do
    found=$(version_of "$(dirname "$manifest")")
    if ! at_least "$found" "$minimum"; then
        echo "$manifest is cross-spawn $found, below $minimum" >&2
        status=1
    fi
done
[ "$status" -eq 0 ]

# npm and the replaced module must still run.
if [ -f "$target/package.json" ]; then
    node -e '
        const spawn = require(process.argv[1]);
        const result = spawn.sync("sh", ["-c", "exit 7"]);
        if (result.status !== 7) throw new Error("cross-spawn did not run a command");
    ' "$target"
fi
npm --version >/dev/null
