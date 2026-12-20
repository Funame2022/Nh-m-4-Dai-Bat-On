#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage: [GOONG_MAPTILES_KEY=<maptiles-key>] scripts/build-flutter-apk.sh <admin|client> [debug|release]

Nếu không truyền key và chưa có assets/goong_secret.local.json riêng, helper dùng
key Maptiles công khai đi kèm dự án trong assets/goong_map_config.json.

Optional:
  API_BASE_URL=<url>  Override backend URL (default: https://buscare-goong-replica.onrender.com)
  FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_MESSAGING_SENDER_ID,
  FIREBASE_PROJECT_ID  Enable instant FCM push when all four are provided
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

for key_file in \
  "$root_dir/$app_dir/assets/goong_secret.local.json" \
  "$root_dir/$app_dir/assets/goong_map_config.json"; do
  if [[ -z "$key" && -s "$key_file" ]]; then
    key="$(sed -n 's/.*"goong_maptiles_key":"\([^"]*\)".*/\1/p' "$key_file" | head -n 1)"
  fi
done
if [[ -z "${key//[[:space:]]/}" ]]; then
  echo "Thiếu cấu hình Maptiles cho $app_dir. Truyền GOONG_MAPTILES_KEY hoặc thêm key vào assets/goong_map_config.json." >&2
  exit 1
fi
if [[ "$key" =~ [[:space:]] || ! "$key" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "GOONG_MAPTILES_KEY không hợp lệ." >&2
  exit 1
fi

api_base_url="${API_BASE_URL:-https://buscare-goong-replica.onrender.com}"
firebase_vars=(
  FIREBASE_API_KEY
  FIREBASE_APP_ID
  FIREBASE_MESSAGING_SENDER_ID
  FIREBASE_PROJECT_ID
)
firebase_count=0
for var in "${firebase_vars[@]}"; do
  if [[ -n "${!var:-}" ]]; then
    firebase_count=$((firebase_count + 1))
  fi
done
if [[ "$firebase_count" -ne 0 && "$firebase_count" -ne "${#firebase_vars[@]}" ]]; then
  echo "Để bật FCM, cần cung cấp đủ FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_MESSAGING_SENDER_ID và FIREBASE_PROJECT_ID." >&2
  exit 1
fi
if [[ "$mode" == "release" && "$api_base_url" != https://* ]]; then
  echo "API_BASE_URL của bản release phải dùng HTTPS." >&2
  exit 1
fi

cd "$root_dir/$app_dir"

firebase_args=()
if [[ "$firebase_count" -eq "${#firebase_vars[@]}" ]]; then
  for var in "${firebase_vars[@]}"; do
    firebase_args+=("--dart-define=$var=${!var}")
  done
fi

flutter build apk "--$mode" \
  "--target-platform=android-arm,android-arm64,android-x64" \
  "--dart-define=GOONG_MAPTILES_KEY=$key" \
  "--dart-define=API_BASE_URL=$api_base_url" \
  "${firebase_args[@]}"
