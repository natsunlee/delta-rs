#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
if [ "$#" -gt 0 ]; then
  WHEEL="$1"
else
  shopt -s nullglob
  wheels=("$REPO_ROOT"/dist/*.whl)
  if [ "${#wheels[@]}" -ne 1 ]; then
    echo "Expected one wheel in $REPO_ROOT/dist, found ${#wheels[@]}" >&2
    exit 1
  fi
  WHEEL="${wheels[0]}"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/tcr-wheel-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

python - <<'PY'
import shutil
import sys

assert sys.implementation.name == "cpython", sys.implementation.name
assert sys.version_info[:2] == (3, 14), sys.version
assert shutil.which("rustc") is None, shutil.which("rustc")
assert shutil.which("cargo") is None, shutil.which("cargo")
print(f"clean interpreter: {sys.version}")
PY

python -m pip install --disable-pip-version-check --no-cache-dir \
  --only-binary=:all: "$WHEEL" pytest arro3-io

cp "$REPO_ROOT/python/tests/test_writer.py" "$WORK/test_writer.py"

python - <<'PY'
import pathlib
import sys

import deltalake
import deltalake._internal as internal

root = pathlib.Path(sys.prefix).resolve()
module = pathlib.Path(deltalake.__file__).resolve()
extension = pathlib.Path(internal.__file__).resolve()
assert module.is_relative_to(root / "lib"), module
assert extension.is_relative_to(root / "lib"), extension
assert extension.suffix == ".so", extension
print(f"installed wheel: {deltalake.__version__} ({extension.name})")
PY

python -m pytest -q -p no:warnings --noconftest -c /dev/null \
  test_writer.py::test_create_write_transaction_explicit_cdc
