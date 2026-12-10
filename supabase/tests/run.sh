#!/usr/bin/env bash
# Runs the PhoneK SQL security tests in a disposable PostgreSQL 16 container.
# Usage: DOCKER_BIN="sudo docker" ./supabase/tests/run.sh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DOCKER_BIN="${DOCKER_BIN:-docker}"
CONTAINER="${PHONEK_TEST_CONTAINER:-phonek-pg-security-test}"

cleanup() {
  $DOCKER_BIN rm -f "$CONTAINER" >/dev/null 2>&1 || true
}
trap cleanup EXIT

cleanup
$DOCKER_BIN run -d --name "$CONTAINER" \
  -e POSTGRES_PASSWORD=test \
  -e POSTGRES_DB=phonek_test \
  postgres:16-alpine >/dev/null

for _ in $(seq 1 60); do
  if $DOCKER_BIN exec "$CONTAINER" psql -U postgres -d phonek_test -c 'select 1' >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

run_sql() {
  $DOCKER_BIN exec -i "$CONTAINER" \
    psql -U postgres -d phonek_test -v ON_ERROR_STOP=1 -q
}

echo "Applying test schema stub..."
run_sql < "$ROOT_DIR/supabase/tests/00_stub.sql"

for migration in "$ROOT_DIR"/supabase/migrations/20261208*.sql; do
  echo "Applying $(basename "$migration")..."
  run_sql < "$migration"
done

echo "Running security tests..."
run_sql < "$ROOT_DIR/supabase/tests/10_security_tests.sql"
