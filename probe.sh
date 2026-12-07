#!/usr/bin/env bash
set -u

destination=${1-}
port=${2-}
destination_pattern='^[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9_:][a-zA-Z0-9_.:%-]*$'
if [[ ${#destination} -gt 253 || ! $destination =~ $destination_pattern ||
      ! $port =~ ^[1-9][0-9]{0,4}$ ]] || (( port > 65535 )); then
    exit 2
fi

options=(-n -T -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=5
    -o PreferredAuthentications=publickey -o ConnectionAttempts=1 -o ClearAllForwardings=yes -o PermitLocalCommand=no
    -o ForwardAgent=no -o ForwardX11=no -o UpdateHostKeys=no
    -o RemoteCommand=none -o ControlMaster=no -o ControlPath=none)
options+=(-p "$port")

remote=$(cat <<'REMOTE'
printf 'ok\n'
export LC_ALL=C
uname -n 2>/dev/null | awk 'NR == 1 && length($0) <= 253 && /^[A-Za-z0-9_][A-Za-z0-9_.-]*$/ { print "hostname " $0 }'
if [ -r /proc/stat ] && [ -r /proc/meminfo ] && [ -r /proc/uptime ]; then
    { head -n 1 /proc/stat; sleep 1; head -n 1 /proc/stat; } |
        awk '$1 == "cpu" {
            total = 0
            for (i = 2; i <= 9; i++) total += $i
            idle = $5 + $6
            if (NR == 2 && total > previous)
                printf "cpu %d\n", 100 * ((total - previous) - (idle - previous_idle)) / (total - previous)
            previous = total
            previous_idle = idle
        }'
    awk '/^MemTotal:/ { total = $2 }
         /^MemAvailable:/ { available = $2; found = 1 }
         END { if (found && total > 0) printf "ram %d\n", 100 * (total - available) / total }' /proc/meminfo
    awk 'NR == 1 { printf "uptime %.0f\n", int($1) }' /proc/uptime
fi
# A slow filesystem must not keep the background probe waiting on storage.
# Leave storage unavailable when the remote host has no compatible timeout.
if command -v timeout >/dev/null 2>&1; then
    if disk=$(timeout -k 1 2 df -Pk / 2>/dev/null); then
        printf '%s\n' "$disk" | awk 'NR == 2 && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $4 ~ /^-?[0-9]+$/ {
            printf "storage %s %s %.0f\n", $3, $2, ($4 < 0 ? 0 : $4)
        }'
    fi
fi
REMOTE
)

timeout -k 1s 10s ssh "${options[@]}" -- "$destination" "$remote" 2>/dev/null | head -c 512
exit "${PIPESTATUS[0]}"
