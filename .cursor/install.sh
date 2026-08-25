#!/usr/bin/env bash
#
# Idempotentes Setup für die Daily-App (Swift-Playgrounds-Paket).
#
# Installiert die Swift-5.10-Toolchain auf Linux — dieselbe Version, die die
# CI (.github/workflows/swift.yml, Job "syntax-check") nutzt. Damit lässt sich
# der schnelle Syntax-Check
#
#     swiftc -parse daily-swift/Daily.swiftpm/Sources/*.swift
#
# lokal ausführen, bevor Änderungen aufs iPad gepullt werden.
#
# Der volle iOS-Build (Job "build-ios") braucht macOS/Xcode und läuft nur auf
# den macOS-Runnern von GitHub — auf Linux nicht möglich (und nicht nötig).

set -euo pipefail

SWIFT_VERSION="5.10"
SWIFT_PLATFORM="ubuntu22.04"
SWIFT_PLATFORM_DIR="ubuntu2204"
SWIFT_DIR="/opt/swift"
SWIFT_BIN="${SWIFT_DIR}/usr/bin"
TARBALL="swift-${SWIFT_VERSION}-RELEASE-${SWIFT_PLATFORM}.tar.gz"
URL="https://download.swift.org/swift-${SWIFT_VERSION}-release/${SWIFT_PLATFORM_DIR}/swift-${SWIFT_VERSION}-RELEASE/${TARBALL}"

echo "==> Swift-Setup für Daily"

# 1) Laufzeit-Abhängigkeiten der Swift-Toolchain (idempotent).
echo "==> Installiere System-Abhängigkeiten"
sudo apt-get update -qq
sudo apt-get install -y -qq --no-install-recommends \
    binutils \
    libncurses6 \
    libpython3-dev \
    libedit2 \
    libxml2 \
    libz3-4 \
    libcurl4 \
    libsqlite3-0 \
    zlib1g

# 2) Toolchain installieren, falls noch nicht in passender Version vorhanden.
if [ -x "${SWIFT_BIN}/swiftc" ] && "${SWIFT_BIN}/swiftc" --version 2>/dev/null | grep -q "Swift version ${SWIFT_VERSION}"; then
    echo "==> Swift ${SWIFT_VERSION} bereits installiert – überspringe Download"
else
    echo "==> Lade Swift ${SWIFT_VERSION} herunter (${URL})"
    tmp_tarball="$(mktemp --suffix=.tar.gz)"
    curl -fsSL -o "${tmp_tarball}" "${URL}"
    echo "==> Entpacke nach ${SWIFT_DIR}"
    sudo rm -rf "${SWIFT_DIR}"
    sudo mkdir -p "${SWIFT_DIR}"
    sudo tar xzf "${tmp_tarball}" -C "${SWIFT_DIR}" --strip-components=1
    rm -f "${tmp_tarball}"
fi

# 3) swift/swiftc systemweit auf den PATH legen (ohne Shell-Profile zu ändern).
echo "==> Verlinke swift/swiftc nach /usr/local/bin"
sudo ln -sf "${SWIFT_BIN}/swift" /usr/local/bin/swift
sudo ln -sf "${SWIFT_BIN}/swiftc" /usr/local/bin/swiftc

# 4) Smoke-Test.
echo "==> Installierte Version:"
swift --version

echo "==> Fertig. Syntax-Check läuft mit:"
echo "    swiftc -parse daily-swift/Daily.swiftpm/Sources/*.swift"
