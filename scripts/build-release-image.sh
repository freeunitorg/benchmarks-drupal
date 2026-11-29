#!/bin/bash
# build-release-image.sh VERSION -- build drupal-bench-freeunit:<version> from a tagged
# FreeUnit release, with the sha256 of that tag's archive checked during the build.
#
#   scripts/build-release-image.sh 1.37.3        # drupal-bench-freeunit:1.37.3
#
# Run it on the benchmark host (the image has to exist there, not on the laptop). The
# archive digest is the one GitHub served when the version was added below; a moved or
# re-packed tag fails the build instead of silently changing what a published column
# measured.
#
# A version that is not listed is refused: add its digest here, taken from
#   curl -fsSL https://github.com/freeunitorg/freeunit/archive/refs/tags/<version>.tar.gz \
#     | sha256sum
set -euo pipefail

VERSION=${1:?usage: build-release-image.sh <1.37.x>}
HERE=$(cd "$(dirname "$0")/.." && pwd)

case "$VERSION" in
1.37.1) SHA256=3b38d767d5fdbade19c42f200dadf0453bab0b1c739a6757fdf7a9c6bef6a2a8 ;;
1.37.2) SHA256=a1eef4f99e9d9f8c9869a702923eedcb39b794b39bf80d3333f60679daf012bb ;;
1.37.3) SHA256=16817408e30eac605857799423fba1fa2851c65d52dea6a3a28d00c6526914dd ;;
*)
    echo "build-release-image.sh: no pinned digest for $VERSION" >&2
    echo "add one to this script; do not build a release unpinned" >&2
    exit 1
    ;;
esac

TAG=${VERSION}
IMAGE="drupal-bench-freeunit:$VERSION"

echo "build-release-image.sh: $VERSION ($SHA256) -> $IMAGE"
docker build \
    -f "$HERE/docker/Dockerfile.freeunit" \
    --build-arg "FREEUNIT_REF=$VERSION" \
    --build-arg "FREEUNIT_SHA256=$SHA256" \
    -t "$IMAGE" \
    "$HERE"
echo "build-release-image.sh: built $IMAGE"
