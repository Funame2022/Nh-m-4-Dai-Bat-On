#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage: [GOONG_MAPTILES_KEY=<maptiles-key>] scripts/build-flutter-apk.sh <admin|client> [debug|release]

GOONG_MAPTILES_KEY chỉ cần truyền lần đầu để lưu cục bộ (hoặc khi muốn đổi key);
các lần build sau tự đọc key đã lưu trong assets/goong_secret.local.json.

Optional:
  API_BASE_URL=<url>  Override backend URL (default: https://buscare-goong-replica.onrender.com)
EOF
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage
  exit 64
fi

app="$1"
mode="${2:-debug}"

case "$app" in
  admin) app_dir="admin-flutter" ;;
  client) app_dir="client-flutter" ;;
  *)
    usage
    exit 64
    ;;
esac

case "$mode" in
  debug|release) ;;
  *)
    usage
    exit 64
    ;;
esac

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

key="${GOONG_MAPTILES_KEY:-}"
if [[ -n "$key" ]]; then
  if [[ "$key" =~ [[:space:]] || ! "$key" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "GOONG_MAPTILES_KEY không được chứa khoảng trắng hoặc ký tự không hợp lệ." >&2
    exit 1
  fi
  GOONG_MAPTILES_KEY="$key" bash "$root_dir/scripts/set-goong-maptiles-key.sh" >/dev/null
fi

key_file="$root_dir/$app_dir/assets/goong_secret.local.json"
if [[ -z "$key" && -s "$key_file" ]]; then
  key="$(sed -n 's/.*"goong_maptiles_key":"\([^"]*\)".*/\1/p' "$key_file" | head -n 1)"
fi
if [[ -z "${key//[[:space:]]/}" ]]; then
  echo "Thiếu GOONG_MAPTILES_KEY và chưa có key cục bộ cho $app_dir. Hãy chạy một lần: GOONG_MAPTILES_KEY=<maptiles-key> bash scripts/set-goong-maptiles-key.sh" >&2
  exit 1
fi
if [[ "$key" =~ [[:space:]] || ! "$key" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "GOONG_MAPTILES_KEY không hợp lệ." >&2
  exit 1
fi

api_base_url="${API_BASE_URL:-https://buscare-goong-replica.onrender.com}"
if [[ "$mode" == "release" && "$api_base_url" != https://* ]]; then
  echo "API_BASE_URL của bản release phải dùng HTTPS." >&2
  exit 1
fi

cd "$root_dir/$app_dir"

flutter build apk "--$mode" \
  "--target-platform=android-arm,android-arm64,android-x64" \
  "--dart-define=GOONG_MAPTILES_KEY=$key" \
  "--dart-define=API_BASE_URL=$api_base_url"
