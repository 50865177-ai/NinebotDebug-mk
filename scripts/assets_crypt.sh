#!/usr/bin/env bash
# 仓库内敏感资产的加解密：页面 index.html 与内置原装固件 Stocks/*.bin。
# 仓库里只放 *.enc（AES-256-CBC + PBKDF2，20 万轮），密钥只存在
# GitHub Actions Secret MK_STOCK_KEY，构建机上解出明文后再打包。
# 因此拿到仓库源码也拼不出能用的 App。
#
#   MK_STOCK_KEY=<64位hex> bash scripts/assets_crypt.sh decrypt   # 加密包 -> 明文
#   MK_STOCK_KEY=<64位hex> bash scripts/assets_crypt.sh encrypt   # 明文 -> 加密包
#   bash scripts/assets_crypt.sh check                            # 只检查数量
set -euo pipefail

SIM="Resources/Simulator"
STOCKS="$SIM/Stocks"
PAGE="$SIM/index.html"
ITER=200000

need_key() {
  if [ -z "${MK_STOCK_KEY:-}" ]; then
    echo "缺少 MK_STOCK_KEY（64 位 hex）" >&2
    exit 2
  fi
}

case "${1:-check}" in
  decrypt)
    need_key
    if [ -f "$PAGE.enc" ]; then
      openssl enc -d -aes-256-cbc -pbkdf2 -iter "$ITER" -in "$PAGE.enc" -out "$PAGE" -pass env:MK_STOCK_KEY
      echo "解出 index.html $(wc -c < "$PAGE") 字节"
    fi
    shopt -s nullglob
    for f in "$STOCKS"/*.bin.enc; do
      out="${f%.enc}"
      openssl enc -d -aes-256-cbc -pbkdf2 -iter "$ITER" -in "$f" -out "$out" -pass env:MK_STOCK_KEY
      echo "解出 $(basename "$out") $(wc -c < "$out") 字节"
    done
    ;;
  encrypt)
    need_key
    if [ -f "$PAGE" ]; then
      openssl enc -aes-256-cbc -pbkdf2 -iter "$ITER" -salt -in "$PAGE" -out "$PAGE.enc" -pass env:MK_STOCK_KEY
      rm "$PAGE"
      echo "加密 index.html"
    fi
    shopt -s nullglob
    for f in "$STOCKS"/*.bin; do
      openssl enc -aes-256-cbc -pbkdf2 -iter "$ITER" -salt -in "$f" -out "$f.enc" -pass env:MK_STOCK_KEY
      rm "$f"
      echo "加密 $(basename "$f")"
    done
    ;;
  check)
    n_page=0; n_stock=0; n_plain=0
    [ -f "$PAGE.enc" ] && n_page=1
    n_stock=$(find "$STOCKS" -maxdepth 1 -name '*.bin.enc' | wc -l | tr -d ' ')
    n_plain=$(find "$STOCKS" -maxdepth 1 -name '*.bin' | wc -l | tr -d ' ')
    echo "页面加密包 $n_page 份，固件加密包 $n_stock 份，仓库内明文 $n_plain 份"
    [ "$n_page" -eq 1 ] || { echo "缺少 index.html.enc" >&2; exit 1; }
    [ "$n_stock" -ge 10 ] || { echo "固件加密包数量不对" >&2; exit 1; }
    if [ "$n_plain" -ne 0 ]; then echo "仓库里混进了明文固件" >&2; exit 1; fi
    ;;
  *)
    echo "用法: $0 {encrypt|decrypt|check}" >&2
    exit 1
    ;;
esac
