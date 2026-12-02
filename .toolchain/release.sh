#!/usr/bin/env bash
set -o igncr  # Git for Windows accepts a CRLF checkout.
set -eu
exec bash "$(cd -- "$(dirname -- "$0")/.." && pwd)/tools/release.sh" "$@"
