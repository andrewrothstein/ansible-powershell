#!/usr/bin/env sh
set -e
MIRROR=https://github.com/PowerShell/PowerShell/releases/download

DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT

# dl <ver> <hashes file> <os> <arch> [archive type] [optional]
# a platform flagged optional is skipped (with a note on stderr) when
# upstream did not publish it for that version; anything else is fatal
dl() {
    ver=$1
    lhashes=$2
    os=$3
    arch=$4
    archive_type=${5:-tar.gz}
    optional=${6:-}

    platform="${os}-${arch}"

    infix=powershell
    if [ "${os}" = "win" ];
    then
        infix=PowerShell
    fi

    # https://github.com/PowerShell/PowerShell/releases/download/v7.4.0/powershell-7.4.0-linux-musl-x64.tar.gz
    # https://github.com/PowerShell/PowerShell/releases/download/v7.4.0/PowerShell-7.4.0-win-x64.zip
    f="${infix}-${ver}-${platform}.${archive_type}"
    url="${MIRROR}/v${ver}/$f"

    sum=$(awk -v f="$f" '{ n = $2; sub(/^\*/, "", n); if (n == f) print tolower($1) }' "$lhashes")
    if [ -z "$sum" ] && [ -n "$optional" ]; then
        echo "NOTE: v$ver publishes no $f, skipping $platform" >&2
        return 0
    fi
    if ! printf '%s' "$sum" | grep -Eq '^[0-9a-f]{64}$'; then
        echo "ERROR: no valid sha256 for $f in hashes.sha256 of v$ver" >&2
        exit 1
    fi
    printf "    # %s\n" "$url"
    printf "    %s: sha256:%s\n" "$platform" "$sum"
}

dl_ver() {
    ver=$1

    # https://github.com/PowerShell/PowerShell/releases/download/v7.4.0/hashes.sha256
    hashes_url="${MIRROR}/v${ver}/hashes.sha256"
    rhashes="${DIR}/powershell-${ver}-hashes.sha256.raw"
    lhashes="${DIR}/powershell-${ver}-hashes.sha256"
    if ! curl -fsSL --proto '=https' --tlsv1.2 -o "$rhashes" "$hashes_url"; then
        echo "ERROR: failed to download $hashes_url" >&2
        exit 1
    fi
    # newer releases publish hashes.sha256 as UTF-16LE with a BOM and CRLF
    if [ "$(head -c 2 "$rhashes" | od -An -tx1 | tr -d ' \n')" = "fffe" ]; then
        iconv -f UTF-16 -t UTF-8 < "$rhashes" | tr -d '\r' > "$lhashes"
    else
        tr -d '\r' < "$rhashes" > "$lhashes"
    fi

    printf "  # %s\n" "$hashes_url"
    printf "  '%s':\n" "$ver"

    dl "$ver" "$lhashes" linux musl-x64
    dl "$ver" "$lhashes" linux arm32 tar.gz optional
    dl "$ver" "$lhashes" linux arm64
    dl "$ver" "$lhashes" linux x64
    dl "$ver" "$lhashes" osx x64 tar.gz optional
    dl "$ver" "$lhashes" win arm64 zip optional
    dl "$ver" "$lhashes" win x64 zip optional
    dl "$ver" "$lhashes" win x86 zip optional
}

for v in "${@:-7.7.0}"; do
    dl_ver "$v"
done
