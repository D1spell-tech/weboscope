#!/usr/bin/env bash
set -euo pipefail

# Build a single universal APK with the three supported Android ABIs.
# Do not add --split-per-abi: releases intentionally publish one APK.
target_platforms=(--target-platform android-arm,android-arm64,android-x64)

if [[ "$#" -eq 2 && "$1" == "--build-number" ]]; then
  build_args=("${target_platforms[@]}" --release --build-number "$2")
elif [[ "$#" -eq 0 ]]; then
  build_args=("${target_platforms[@]}" --release)
else
  echo "Usage: $0 [--build-number NUMBER]" >&2
  exit 2
fi

max_attempts=4

for ((attempt = 1; attempt <= max_attempts; attempt++)); do
  log_file="$(mktemp)"
  echo "::group::Flutter APK build (attempt ${attempt}/${max_attempts})"

  set +e
  flutter build apk "${build_args[@]}" 2>&1 | tee "$log_file"
  build_status=${PIPESTATUS[0]}
  set -e

  echo "::endgroup::"

  if [[ "$build_status" -eq 0 ]]; then
    rm -f "$log_file"
    exit 0
  fi

  if ! grep -Eiq \
    'status code (429|500|502|503|504)|Too Many Requests|Could not GET|Could not get resource|timed out|Connection reset|Temporary failure in name resolution|UnknownHostException|Gradle threw an error while downloading artifacts' \
    "$log_file"; then
    echo "Build failed for a non-transient error; not retrying." >&2
    rm -f "$log_file"
    exit "$build_status"
  fi

  if [[ "$attempt" -eq "$max_attempts" ]]; then
    echo "Build failed after ${max_attempts} attempts due to transient dependency/network errors." >&2
    rm -f "$log_file"
    exit "$build_status"
  fi

  delay=$((30 * (2 ** (attempt - 1))))
  echo "Temporary dependency/network error. Retrying in ${delay}s (attempt $((attempt + 1))/${max_attempts})." >&2
  rm -f "$log_file"
  sleep "$delay"
done
