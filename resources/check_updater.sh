#!/bin/bash

# plutonium.exe is a WPF app and does not run under Wine.
# This Linux updater pulls the same CDN files into the Plutonium directory.
# https://github.com/mxve/plutonium-updater.rs

PLUTONIUM_DIRECTORY="${PLUTONIUM_DIRECTORY:-/t6server/plutonium}"
DOWNLOAD_DIRECTORY="${DOWNLOAD_DIRECTORY:-/t6server/downloaded_files}"
UPDATER_DIR="$DOWNLOAD_DIRECTORY/plutonium-updater"
UPDATER_URL="https://github.com/mxve/plutonium-updater.rs/releases/download/v0.4.5/plutonium-updater-x86_64-unknown-linux-gnu.tar.gz"
BOOTSTRAPPER="$PLUTONIUM_DIRECTORY/bin/plutonium-bootstrapper-win32.exe"

mkdir -p "$UPDATER_DIR" "$PLUTONIUM_DIRECTORY"

if [ ! -x "$UPDATER_DIR/plutonium-updater" ]; then
	echo "Downloading the Linux Plutonium updater..."
	if ! wget -O "$UPDATER_DIR/plutonium-updater.tar.gz" "$UPDATER_URL" -q --show-progress; then
		echo "Failed to download $UPDATER_URL"
		if [ ! -f "$BOOTSTRAPPER" ]; then
			exit 1
		fi
		echo "Using the Plutonium files already in $PLUTONIUM_DIRECTORY"
		exit 0
	fi
	tar -xzf "$UPDATER_DIR/plutonium-updater.tar.gz" -C "$UPDATER_DIR"
	chmod +x "$UPDATER_DIR/plutonium-updater"
fi

echo "Updating Plutonium files..."
if "$UPDATER_DIR/plutonium-updater" -d "$PLUTONIUM_DIRECTORY" --no-color; then
	echo "Plutonium files updated."
	exit 0
fi

echo "Plutonium updater failed."
if [ ! -f "$BOOTSTRAPPER" ]; then
	exit 1
fi
echo "Using the Plutonium files already in $PLUTONIUM_DIRECTORY"
exit 0
