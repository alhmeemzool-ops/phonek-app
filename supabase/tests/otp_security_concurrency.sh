#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?DATABASE_URL is required}"
key_hash="$(printf 'phonek-otp-concurrency-test' | sha256sum | awk '{print $1}')"
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -c "delete from public.phone_otp_rate_limits where key_hash = '$key_hash'"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

for i in $(seq 1 24); do
  (
    psql "$DATABASE_URL" -qAt -v ON_ERROR_STOP=1 \
      -c "select public.consume_otp_ip_quota('$key_hash', 3600, 5)" \
      > "$tmp_dir/$i"
  ) &
done
wait

allowed="$(grep -hxc 't' "$tmp_dir"/* | awk '{sum += $1} END {print sum + 0}')"
blocked="$(grep -hxc 'f' "$tmp_dir"/* | awk '{sum += $1} END {print sum + 0}')"
test "$allowed" -eq 5
test "$blocked" -eq 19
echo "PASS: 24 concurrent requests produced exactly 5 allowed and 19 blocked."
