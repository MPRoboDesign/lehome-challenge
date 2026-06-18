#!/bin/bash
# Builds and pushes the lehome-challenge image with setup_novnc_stream.sh
# baked in. Run from any machine that has the base image available locally
# (docker pull/load) and is logged into the target registry (docker login).
#
# Usage: ./scripts/build_novnc_image.sh [base_image] [target_image]
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_IMAGE="${1:-lehome-challenge:latest}"
TARGET_IMAGE="${2:-mproboticist/lehome-challenge:v1.1}"

if ! docker image inspect "$BASE_IMAGE" > /dev/null 2>&1; then
    echo "FATAL: base image '$BASE_IMAGE' not found locally."
    echo "Load it first, e.g.: docker load -i lehome-challenge.tar.gz"
    echo "or: docker pull mproboticist/lehome-challenge:v1.0"
    exit 1
fi

BUILD_DIR=$(mktemp -d)
trap 'rm -rf "$BUILD_DIR"' EXIT

cp "$SCRIPT_DIR/setup_novnc_stream.sh" "$BUILD_DIR/"

cat > "$BUILD_DIR/Dockerfile" << EOF
FROM ${BASE_IMAGE}
COPY setup_novnc_stream.sh /opt/lehome-challenge/setup_novnc_stream.sh
RUN chmod +x /opt/lehome-challenge/setup_novnc_stream.sh
EOF

echo "==> Building ${TARGET_IMAGE} from ${BASE_IMAGE}"
docker build -t "$TARGET_IMAGE" -f "$BUILD_DIR/Dockerfile" "$BUILD_DIR"

echo "==> Pushing ${TARGET_IMAGE}"
docker push "$TARGET_IMAGE"

echo "Done: ${TARGET_IMAGE}"
