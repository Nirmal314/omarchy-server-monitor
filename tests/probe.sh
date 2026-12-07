#!/usr/bin/env bash
set -euo pipefail

plugin_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

cat > "$stage/ssh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$@" > "$PROBE_TEST_ARGS"
case "$PROBE_TEST_MODE" in
    metrics|slow-disk|failed-disk) exec sh -c "${@: -1}" ;;
    noisy) head -c 1024 /dev/zero | tr '\000' x ;;
    fail) exit 255 ;;
esac
MOCK

cat > "$stage/df" <<'MOCK'
#!/usr/bin/env bash
case "$PROBE_TEST_MODE" in
    slow-disk) exec sleep 60 ;;
    failed-disk) echo 'Filesystem output was incomplete'; exit 1 ;;
esac
printf '%s\n' 'Filesystem 1024-blocks Used Available Capacity Mounted on' '/dev/mock 100 40 50 45% /'
MOCK

chmod +x "$stage/ssh" "$stage/df"
export PATH="$stage:$PATH"
export PROBE_TEST_ARGS="$stage/args"

if bash "$plugin_dir/probe.sh" '-oProxyCommand=bad' 22 || [[ -e $PROBE_TEST_ARGS ]]; then
    echo 'An invalid destination reached SSH' >&2
    exit 1
fi

PROBE_TEST_MODE=metrics bash "$plugin_dir/probe.sh" test@localhost 2222 > "$stage/output"
for expected in -n -T BatchMode=yes StrictHostKeyChecking=yes ForwardAgent=no ForwardX11=no ClearAllForwardings=yes UpdateHostKeys=no 2222 test@localhost; do
    grep -Fxq -- "$expected" "$PROBE_TEST_ARGS"
done
grep -Fxq 'ok' "$stage/output"
grep -Exq 'cpu [0-9]+' "$stage/output"
grep -Fxq 'storage 40 100 50' "$stage/output"

for mode in slow-disk failed-disk; do
    PROBE_TEST_MODE="$mode" timeout 7 bash "$plugin_dir/probe.sh" test@localhost 22 > "$stage/output"
    grep -Fxq 'ok' "$stage/output"
    grep -Exq 'cpu [0-9]+' "$stage/output"
    if grep -q '^storage ' "$stage/output"; then
        echo 'Storage should be omitted if the disk query times out or fails' >&2
        exit 1
    fi
done

PROBE_TEST_MODE=noisy bash "$plugin_dir/probe.sh" test@localhost 22 > "$stage/output" || true
[[ $(wc -c < "$stage/output") -eq 512 ]]

exit_code=0
PROBE_TEST_MODE=fail bash "$plugin_dir/probe.sh" test@localhost 22 > "$stage/output" || exit_code=$?
[[ $exit_code -eq 255 && ! -s "$stage/output" ]]

printf '%s\n' 'Probe checks passed.'
