#!/usr/bin/env bash
set -euo pipefail

mkdir -p inputs
download() {
  if [[ ! -f "$2" ]]; then
    curl --fail --location --retry 3 --continue-at - --output "$2.partial" "$1"
    mv "$2.partial" "$2"
  fi
}

download https://reproducibility.worldbank.org/catalog/428/download/1223 \
  inputs/b-ready-2025.zip
download https://www.worldbank.org/content/dam/sites/b-ready/documents/excel/B-READY_ALL_DATA_2025.zip \
  inputs/b-ready-2025-published.zip
unzip -oq inputs/b-ready-2025.zip -d inputs/package
unzip -oq inputs/b-ready-2025-published.zip -d inputs/published
