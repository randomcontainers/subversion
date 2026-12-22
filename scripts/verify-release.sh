#!/bin/sh
# Checks the signatures of a Subversion release tarball.
#
# usage: verify-release.sh KEYRING SIGNATURES TARBALL
#
# SIGNATURES is the release's .asc file, which holds one armored signature per
# release signer. The signers change from release to release, and gpgv fails
# when a single key is missing from its keyring, so it runs once per
# signature here. The tarball passes when at least one signature by a key in
# KEYRING is good and none is bad. A signature by an unknown, expired or
# revoked key is reported and does not count. gpgv sees a revocation only once
# it is in KEYRING, so refresh the keyring when Apache's KEYS file changes.
set -eu

if [ "$#" -ne 3 ]; then
	echo "usage: verify-release.sh KEYRING SIGNATURES TARBALL" >&2
	exit 2
fi
keyring=$1
signatures=$2
tarball=$3

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk -v dir="$tmp" '
	/^-----BEGIN PGP SIGNATURE-----/ { n++; file = dir "/" n ".asc" }
	file { print > file }
	/^-----END PGP SIGNATURE-----/ { close(file); file = "" }
' "$signatures"

good=0
bad=0
n=1
while [ -e "$tmp/$n.asc" ]; do
	gpgv --status-fd 1 --keyring "$keyring" "$tmp/$n.asc" "$tarball" \
		> "$tmp/status" 2> "$tmp/log" || true
	if grep -q '^\[GNUPG:\] BADSIG ' "$tmp/status"; then
		result=bad
		bad=$((bad + 1))
	elif grep -q '^\[GNUPG:\] GOODSIG ' "$tmp/status"; then
		result=good
		good=$((good + 1))
	else
		result='not counted'
	fi
	echo "signature $n: $result"
	cat "$tmp/log"
	n=$((n + 1))
done

echo "$((n - 1)) signatures: $good good, $bad bad"
if [ "$good" -eq 0 ] || [ "$bad" -ne 0 ]; then
	echo "$tarball does not have the signatures it needs" >&2
	exit 1
fi
