#!/usr/bin/env bash
# Problem Statement 2, Objective 1: System Health Monitoring Script
#
# Checks CPU, memory, disk usage and the top running processes.
# Prints an alert to the console and appends it to a log file when a
# threshold is exceeded.
#
# Usage:
#   ./scripts/system_health_monitor.sh
#   CPU_THRESHOLD=70 MEM_THRESHOLD=75 DISK_THRESHOLD=85 ./scripts/system_health_monitor.sh
#   LOG_FILE=/tmp/health.log ./scripts/system_health_monitor.sh

set -u

CPU_THRESHOLD="${CPU_THRESHOLD:-80}"
MEM_THRESHOLD="${MEM_THRESHOLD:-80}"
DISK_THRESHOLD="${DISK_THRESHOLD:-80}"
DISK_PATH="${DISK_PATH:-/}"
LOG_FILE="${LOG_FILE:-./system_health.log}"
TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S')"
ALERTS=0

log() {
    local level="$1"
    local message="$2"
    local line="[$TIMESTAMP] [$level] $message"
    echo "$line"
    echo "$line" >> "$LOG_FILE"
}

alert_if_above() {
    local metric="$1"
    local value="$2"
    local threshold="$3"
    if awk -v v="$value" -v t="$threshold" 'BEGIN { exit !(v > t) }'; then
        log "ALERT" "$metric usage is ${value}% (threshold: ${threshold}%)"
        ALERTS=$((ALERTS + 1))
    else
        log "OK" "$metric usage is ${value}% (threshold: ${threshold}%)"
    fi
}

# CPU: sample /proc/stat twice, one second apart, and calculate busy time.
read -r _ user1 nice1 system1 idle1 iowait1 irq1 softirq1 steal1 _ < /proc/stat
sleep 1
read -r _ user2 nice2 system2 idle2 iowait2 irq2 softirq2 steal2 _ < /proc/stat

cpu_total_1=$((user1 + nice1 + system1 + idle1 + iowait1 + irq1 + softirq1 + steal1))
cpu_total_2=$((user2 + nice2 + system2 + idle2 + iowait2 + irq2 + softirq2 + steal2))
cpu_idle_1=$((idle1 + iowait1))
cpu_idle_2=$((idle2 + iowait2))
cpu_total_delta=$((cpu_total_2 - cpu_total_1))
cpu_idle_delta=$((cpu_idle_2 - cpu_idle_1))

if [ "$cpu_total_delta" -gt 0 ]; then
    CPU_USAGE="$(awk -v total="$cpu_total_delta" -v idle="$cpu_idle_delta" \
        'BEGIN { printf "%.1f", (1 - idle / total) * 100 }')"
else
    CPU_USAGE="0.0"
fi

# Memory: use MemAvailable from /proc/meminfo (more accurate than "free").
MEM_TOTAL_KB="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
MEM_AVAILABLE_KB="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)"
MEM_USAGE="$(awk -v total="$MEM_TOTAL_KB" -v available="$MEM_AVAILABLE_KB" \
    'BEGIN { printf "%.1f", (1 - available / total) * 100 }')"

# Disk: percentage used on the configured path.
DISK_USAGE="$(df -P "$DISK_PATH" | awk 'NR == 2 { gsub("%", "", $5); print $5 }')"

echo "===== System Health Report: $TIMESTAMP ====="
alert_if_above "CPU" "$CPU_USAGE" "$CPU_THRESHOLD"
alert_if_above "Memory" "$MEM_USAGE" "$MEM_THRESHOLD"
alert_if_above "Disk ($DISK_PATH)" "$DISK_USAGE" "$DISK_THRESHOLD"

echo
echo "Top 5 processes by CPU:"
ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head -n 6

echo
echo "Top 5 processes by memory:"
ps -eo pid,comm,%cpu,%mem --sort=-%mem | head -n 6

echo
if [ "$ALERTS" -gt 0 ]; then
    log "SUMMARY" "$ALERTS threshold(s) exceeded. See alerts above."
    exit 1
fi

log "SUMMARY" "All monitored metrics are within thresholds."
exit 0
