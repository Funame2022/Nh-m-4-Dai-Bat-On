#!/usr/bin/env bash
set -euo pipefail

key="${GOONG_MAPTILES_KEY:-}"
if [[ -z "${key//[[:space:]]/}" ]]; then
  cat >&2 <<'EOF'
Thiếu GOONG_MAPTILES_KEY.
Chạy một lần: GOONG_MAPTILES_KEY=<maptiles-key> bash scripts/set-goong-maptiles-key.sh
Sau đó mọi lệnh flutter build/run và helper sẽ tự dùng key đã lưu cục bộ.
EOF
  exit 1
fi
if [[ "$key" =~ [[:space:]] || ! "$key" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "GOONG_MAPTILES_KEY không hợp lệ (chỉ gồm chữ, số, '.', '_' hoặc '-')." >&2
  exit 1
fi

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
umask 077
for app_dir in admin-flutter client-flutter; do
  mkdir -p "$root_dir/$app_dir/assets"
  target="$root_dir/$app_dir/assets/goong_secret.local.json"
  printf '{"goong_maptiles_key":"%s"}\n' "$key" > "$target"
  chmod 600 "$target" 2>/dev/null || true
done
echo "Đã lưu Goong Maptiles key cục bộ cho admin-flutter và client-flutter (file đã gitignore, không in key)."
