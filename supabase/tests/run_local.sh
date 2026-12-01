#!/bin/zsh
# Runs the schema and the rules tests on a throwaway local Postgres (Homebrew postgresql@16).
# Usage: ./supabase/tests/run_local.sh     Every line should say PASS.
set -e
PG=/opt/homebrew/opt/postgresql@16/bin
DIR=$(mktemp -d)
PORT=55499
export LC_ALL=en_US.UTF-8
$PG/initdb -D $DIR -U postgres -A trust >/dev/null
echo "unix_socket_directories = ''" >> $DIR/postgresql.conf
$PG/pg_ctl -D $DIR -o "-p $PORT" -l $DIR/log start >/dev/null
sleep 2
p() { $PG/psql -h 127.0.0.1 -p $PORT -U postgres -X -q -v ON_ERROR_STOP=1 "$@"; }
HERE=${0:a:h}
p -c "create database harmony_test;"
p -d harmony_test -f $HERE/auth_stub.sql
p -d harmony_test -f $HERE/../migrations/20261201000000_initial_schema.sql
p -d harmony_test -f $HERE/rules_test.sql 2>&1 | grep -oE "(PASS|FAIL).*"
$PG/pg_ctl -D $DIR stop >/dev/null
rm -rf $DIR
