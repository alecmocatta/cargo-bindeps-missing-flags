#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

log_dir="${TMPDIR:-/tmp}/cargo-bindeps-missing-flags-repro"
target_dir="$log_dir/target"
rm -rf "$log_dir"
mkdir -p "$log_dir"

echo "[1/3] Build producer directly (control case)"
cargo build \
  --target-dir "$target_dir" \
  --manifest-path producer/Cargo.toml \
  --target x86_64-unknown-linux-musl \
  -vv >"$log_dir/build.log" 2>&1

echo "[2/3] Build producer via artifact build-dependency"
set +e
cargo build \
  --target-dir "$target_dir" \
  --manifest-path Cargo.toml \
  -vv >"$log_dir/build-dep.log" 2>&1
build_dep_status=$?
set -e

echo "cargo build (consumer root crate) exit status: $build_dep_status"

echo "[3/3] Extract producer rustc invocations"
build_line="$(grep -E "rustc --crate-name producer .*--target x86_64-unknown-linux-musl" "$log_dir/build.log" | tail -n 1 || true)"
build_dep_line="$(grep -E "rustc --crate-name producer .*--target x86_64-unknown-linux-musl" "$log_dir/build-dep.log" | tail -n 1 || true)"

echo ""
echo "producer rustc line from cargo build:"
build_cmd="rustc --crate-name producer${build_line#*rustc --crate-name producer}"
build_cmd="${build_cmd%%\`*}"
echo "$build_cmd"
echo ""
echo "producer rustc line from cargo build (artifact build-dep path):"
build_dep_cmd="rustc --crate-name producer${build_dep_line#*rustc --crate-name producer}"
build_dep_cmd="${build_dep_cmd%%\`*}"
echo "$build_dep_cmd"
echo ""

if [[ -z "$build_line" || -z "$build_dep_line" ]]; then
  echo "ERROR: could not find producer rustc invocation in one of the logs"
  echo "build log: $log_dir/build.log"
  echo "build-dep log: $log_dir/build-dep.log"
  exit 1
fi

check_flag() {
  local flag="$1"
  if [[ "$build_cmd" == *"$flag"* ]]; then
    echo "build: has    $flag"
  else
    echo "build: MISSING $flag"
  fi

  if [[ "$build_dep_cmd" == *"$flag"* ]]; then
    echo "build-dep: has    $flag"
  else
    echo "build-dep: MISSING $flag"
  fi
}

check_flag "-C opt-level=1"
check_flag "-C panic=abort"
check_flag "-C debug-assertions=on"
check_flag "-C linker=rust-lld"

echo ""
echo "logs written to: $log_dir"
