#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/bin"
cat > "$tmp_dir/bin/flutter" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$STUB_ARGS_FILE"
EOF
chmod +x "$tmp_dir/bin/flutter"

repo="$tmp_dir/repo"
mkdir -p "$repo/scripts" "$repo/admin-flutter" "$repo/client-flutter"
cp "$root_dir/scripts/build-flutter-apk.sh" "$root_dir/scripts/set-goong-maptiles-key.sh" "$repo/scripts/"
chmod +x "$repo/scripts/"*.sh
build_script="$repo/scripts/build-flutter-apk.sh"

args_file="$tmp_dir/args"
out_file="$tmp_dir/out"
err_file="$tmp_dir/err"
dummy_key="maptiles-test-key"

if PATH="$tmp_dir/bin:$PATH" STUB_ARGS_FILE="$args_file" \
  "$build_script" admin debug >"$out_file" 2>"$err_file"; then
  echo "FAIL: thiếu key và chưa có key cục bộ nhưng script vẫn thành công" >&2
  exit 1
fi
if [[ -e "$args_file" ]]; then
  echo "FAIL: script gọi flutter dù thiếu key" >&2
  exit 1
fi
if grep -q "Thiếu GOONG_MAPTILES_KEY" "$err_file"; then
  :
else
  echo "FAIL: không có thông báo thiếu key rõ ràng" >&2
  exit 1
fi

if ! GOONG_MAPTILES_KEY="$dummy_key" PATH="$tmp_dir/bin:$PATH" STUB_ARGS_FILE="$args_file" \
  "$build_script" client release >"$out_file" 2>"$err_file"; then
  echo "FAIL: build với dummy key thất bại" >&2
  cat "$err_file" >&2
  exit 1
fi

for expected in \
  "build" \
  "apk" \
  "--release" \
  "--target-platform=android-arm,android-arm64,android-x64" \
  "--dart-define=GOONG_MAPTILES_KEY=$dummy_key" \
  "--dart-define=API_BASE_URL=https://buscare-goong-replica.onrender.com"; do
  if ! grep -Fxq -- "$expected" "$args_file"; then
    echo "FAIL: thiếu tham số flutter: $expected" >&2
    exit 1
  fi
done

if grep -q -- "$dummy_key" "$out_file" "$err_file"; then
  echo "FAIL: script in key ra output" >&2
  exit 1
fi

for app_dir in admin-flutter client-flutter; do
  secret_file="$repo/$app_dir/assets/goong_secret.local.json"
  if [[ ! -s "$secret_file" ]] || ! grep -Fq -- "\"$dummy_key\"" "$secret_file"; then
    echo "FAIL: key không được lưu cục bộ cho $app_dir" >&2
    exit 1
  fi
done

rm -f "$args_file"
if ! env -u GOONG_MAPTILES_KEY PATH="$tmp_dir/bin:$PATH" STUB_ARGS_FILE="$args_file" \
  "$build_script" admin debug >"$out_file" 2>"$err_file"; then
  echo "FAIL: build lại không truyền key nhưng có key cục bộ bị lỗi" >&2
  cat "$err_file" >&2
  exit 1
fi
if ! grep -Fxq -- "--dart-define=GOONG_MAPTILES_KEY=$dummy_key" "$args_file"; then
  echo "FAIL: build lại không dùng key cục bộ đã lưu" >&2
  exit 1
fi
if grep -q -- "$dummy_key" "$out_file" "$err_file"; then
  echo "FAIL: build lại in key ra output" >&2
  exit 1
fi

if GOONG_MAPTILES_KEY="bad key" PATH="$tmp_dir/bin:$PATH" STUB_ARGS_FILE="$args_file" \
  "$build_script" admin debug >"$out_file" 2>"$err_file"; then
  echo "FAIL: key có khoảng trắng vẫn được chấp nhận" >&2
  exit 1
fi

if GOONG_MAPTILES_KEY="$dummy_key" API_BASE_URL="http://localhost:3000" PATH="$tmp_dir/bin:$PATH" \
  STUB_ARGS_FILE="$args_file" "$build_script" admin release >"$out_file" 2>"$err_file"; then
  echo "FAIL: release chấp nhận API_BASE_URL HTTP" >&2
  exit 1
fi

if GOONG_MAPTILES_KEY="key-bad!char" PATH="$tmp_dir/bin:$PATH" STUB_ARGS_FILE="$args_file" \
  "$build_script" admin debug >"$out_file" 2>"$err_file"; then
  echo "FAIL: key có ký tự không hợp lệ vẫn được chấp nhận" >&2
  exit 1
fi

echo "PASS: build-flutter-apk helper tests"
