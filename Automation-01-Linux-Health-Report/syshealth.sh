#!/bin/bash
#
# Project : Linux Server HTML Health Report
# File    : syshealth.sh
# Author  : Manvith Katoor
# Purpose : Collect Linux server health metrics and generate an HTML report.
#
# Usage:
#   ./syshealth.sh
#   sudo ./syshealth.sh
#   ./syshealth.sh --output-dir /path/to/reports
#
# The script is designed for Ubuntu and uses standard Linux utilities.

set -Eeuo pipefail
IFS=$'\n\t'
umask 027

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="${SCRIPT_DIR}/reports"
TOP_N_DIRS=10

log()  { printf '[INFO] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
die()  { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

on_error() {
    local rc=$?
    printf '[ERROR] Command failed near line %s (exit code %s).\n' \
        "${BASH_LINENO[0]:-unknown}" "$rc" >&2
    exit "$rc"
}
trap on_error ERR

usage() {
    cat <<EOF
Usage: $(basename "$0") [--output-dir DIRECTORY] [--help]

Options:
  --output-dir DIRECTORY   Directory in which the HTML report is saved.
  -h, --help               Show this help message.
EOF
}

while (($#)); do
    case "$1" in
        --output-dir)
            (($# >= 2)) || die "--output-dir requires a directory."
            OUTPUT_DIR="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            die "Unknown option: $1"
            ;;
    esac
done

# Check commands used by this script.
REQUIRED_COMMANDS=(
    awk cat date df du free head hostname id mkdir mktemp numfmt
    ps sed sort uname uptime wc
)

for cmd in "${REQUIRED_COMMANDS[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || die "Required command not found: $cmd"
done

# Convert text to safe HTML text content.
html_escape() {
    sed \
        -e 's/&/\&amp;/g' \
        -e 's/</\&lt;/g' \
        -e 's/>/\&gt;/g' \
        -e 's/"/\&quot;/g' \
        -e "s/'/\&#39;/g"
}

# Read OS details from the standard os-release file.
OS_NAME="Unknown"
OS_VERSION="Unknown"
if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    OS_NAME="${PRETTY_NAME:-${NAME:-Unknown}}"
    OS_VERSION="${VERSION_ID:-Unknown}"
fi

HOST_NAME="$(hostname 2>/dev/null || printf 'Unknown')"
IP_ADDRESS="$(hostname -I 2>/dev/null | awk '{$1=$1; print;}' || true)"
[[ -n "$IP_ADDRESS" ]] || IP_ADDRESS="Unavailable"
KERNEL_VERSION="$(uname -r 2>/dev/null || printf 'Unknown')"
UPTIME_TEXT="$(uptime -p 2>/dev/null || uptime 2>/dev/null || printf 'Unknown')"
LOAD_AVERAGE="$(awk '{print $1 " / " $2 " / " $3}' /proc/loadavg 2>/dev/null || printf 'Unavailable')"

# Count processes without counting the header line.
PROCESS_COUNT="$(ps -e --no-headers 2>/dev/null | wc -l | awk '{print $1}')"

# Get memory values in MiB from the "Mem:" row.
read -r MEM_TOTAL MEM_USED MEM_AVAILABLE < <(
    free -m | awk '/^Mem:/ {print $2, $3, $7}'
)
MEM_TOTAL="${MEM_TOTAL:-0}"
MEM_USED="${MEM_USED:-0}"
MEM_AVAILABLE="${MEM_AVAILABLE:-0}"

if (( MEM_TOTAL > 0 )); then
    MEM_PERCENT=$(( MEM_USED * 100 / MEM_TOTAL ))
else
    MEM_PERCENT=0
fi

# Find the filesystem mounted at / rather than assuming a device name.
read -r ROOT_FS ROOT_SIZE ROOT_USED ROOT_AVAILABLE ROOT_PERCENT < <(
    df -P -h / | awk 'NR==2 {print $1, $2, $3, $4, $5}'
)
ROOT_FS="${ROOT_FS:-Unknown}"
ROOT_SIZE="${ROOT_SIZE:-Unknown}"
ROOT_USED="${ROOT_USED:-Unknown}"
ROOT_AVAILABLE="${ROOT_AVAILABLE:-Unknown}"
ROOT_PERCENT="${ROOT_PERCENT:-Unknown}"

read -r INODE_TOTAL INODE_USED INODE_FREE INODE_PERCENT < <(
    df -P -i / | awk 'NR==2 {print $2, $3, $4, $5}'
)
INODE_TOTAL="${INODE_TOTAL:-Unknown}"
INODE_USED="${INODE_USED:-Unknown}"
INODE_FREE="${INODE_FREE:-Unknown}"
INODE_PERCENT="${INODE_PERCENT:-Unknown}"

# Prepare report directory and a temporary working file.
mkdir -p -- "$OUTPUT_DIR"
[[ -d "$OUTPUT_DIR" && -w "$OUTPUT_DIR" ]] || die "Output directory is not writable: $OUTPUT_DIR"

REPORT_FILE="${OUTPUT_DIR}/Server-Health-Report-${HOST_NAME}-$(date +%Y%m%d-%H%M%S).html"
TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf -- "$TMP_DIR"
}
trap cleanup EXIT

# Collect the largest immediate subdirectories from common data locations.
# du is run without sudo by default; inaccessible paths are skipped.
DU_INPUTS=()
for path in /home /var/log /opt; do
    [[ -d "$path" ]] && DU_INPUTS+=("$path")
done

DIRECTORY_ROWS="${TMP_DIR}/directory_rows.html"
: > "$DIRECTORY_ROWS"

if ((${#DU_INPUTS[@]})); then
    (du -x -B1 --max-depth=1 "${DU_INPUTS[@]}" 2>/dev/null || true) |
        sort -nr |
        head -n "$TOP_N_DIRS" |
        while IFS=$'\t' read -r bytes directory; do
            [[ -n "${directory:-}" ]] || continue
            human_size="$(numfmt --to=iec --suffix=B "$bytes" 2>/dev/null || printf '%s bytes' "$bytes")"
            safe_size="$(printf '%s' "$human_size" | html_escape)"
            safe_directory="$(printf '%s' "$directory" | html_escape)"
            printf '<tr><td>%s</td><td>%s</td></tr>\n' \
                "$safe_size" "$safe_directory"
        done > "$DIRECTORY_ROWS"
fi

if [[ ! -s "$DIRECTORY_ROWS" ]]; then
    printf '<tr><td colspan="2">No directory data available (permissions or empty scan).</td></tr>\n' \
        > "$DIRECTORY_ROWS"
fi

# Escape collected values before inserting them into HTML.
SAFE_GENERATED="$(date '+%Y-%m-%d %H:%M:%S %Z' | html_escape)"
SAFE_HOST="$(printf '%s' "$HOST_NAME" | html_escape)"
SAFE_OS="$(printf '%s' "$OS_NAME" | html_escape)"
SAFE_VERSION="$(printf '%s' "$OS_VERSION" | html_escape)"
SAFE_KERNEL="$(printf '%s' "$KERNEL_VERSION" | html_escape)"
SAFE_IP="$(printf '%s' "$IP_ADDRESS" | html_escape)"
SAFE_UPTIME="$(printf '%s' "$UPTIME_TEXT" | html_escape)"
SAFE_LOAD="$(printf '%s' "$LOAD_AVERAGE" | html_escape)"
SAFE_PROCESSES="$(printf '%s' "$PROCESS_COUNT" | html_escape)"
SAFE_MEM_USED="$(printf '%s' "$MEM_USED" | html_escape)"
SAFE_MEM_TOTAL="$(printf '%s' "$MEM_TOTAL" | html_escape)"
SAFE_MEM_PERCENT="$(printf '%s' "$MEM_PERCENT" | html_escape)"
SAFE_ROOT_FS="$(printf '%s' "$ROOT_FS" | html_escape)"
SAFE_ROOT_SIZE="$(printf '%s' "$ROOT_SIZE" | html_escape)"
SAFE_ROOT_USED="$(printf '%s' "$ROOT_USED" | html_escape)"
SAFE_ROOT_AVAILABLE="$(printf '%s' "$ROOT_AVAILABLE" | html_escape)"
SAFE_ROOT_PERCENT="$(printf '%s' "$ROOT_PERCENT" | html_escape)"
SAFE_INODE_PERCENT="$(printf '%s' "$INODE_PERCENT" | html_escape)"
SAFE_INODE_USED="$(printf '%s' "$INODE_USED" | html_escape)"
SAFE_INODE_TOTAL="$(printf '%s' "$INODE_TOTAL" | html_escape)"

# Write the complete HTML report atomically.
TEMP_REPORT="${TMP_DIR}/report.html"

cat > "$TEMP_REPORT" <<EOF
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="description" content="Linux server health report">
<title>Linux Server Health Report - ${SAFE_HOST}</title>
<style>
:root{color-scheme:light;--bg:#f3f6fb;--panel:#fff;--ink:#172033;--muted:#64748b;--line:#e5eaf2;--blue:#2563eb}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.55 system-ui,-apple-system,"Segoe UI",sans-serif}
main{width:min(1100px,calc(100% - 32px));margin:34px auto}
header,.card{background:var(--panel);border:1px solid var(--line);border-radius:15px;padding:20px}
header{margin-bottom:18px}
h1{margin:0 0 5px;font-size:clamp(1.6rem,4vw,2.2rem)}
h2{font-size:1.1rem;margin:26px 0 12px}
.sub,.muted{color:var(--muted)}
.grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:13px}
.metric{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:17px;min-width:0}
.metric span{display:block;color:var(--muted);font-size:.85rem}
.metric strong{display:block;font-size:1.45rem;margin-top:5px;overflow-wrap:anywhere}
.two{display:grid;grid-template-columns:1fr 1fr;gap:14px}
dl{display:grid;grid-template-columns:1fr 1.2fr;gap:9px 14px;margin:0}
dt{color:var(--muted)}dd{margin:0;font-weight:650;overflow-wrap:anywhere}
.table-wrap{overflow-x:auto}
table{width:100%;border-collapse:collapse;min-width:420px}
th,td{text-align:left;padding:11px;border-bottom:1px solid var(--line)}
th{color:var(--muted);font-size:.8rem;text-transform:uppercase}
footer{text-align:center;color:var(--muted);font-size:.82rem;margin:24px}
@media(max-width:780px){.grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:560px){main{width:calc(100% - 20px);margin:16px auto}.two{grid-template-columns:1fr}.grid{gap:9px}.metric{padding:13px}}
@media print{body{background:#fff}main{width:100%;margin:0}.metric,header,.card{break-inside:avoid}}
</style>
</head>
<body>
<main>
<header>
<h1>Linux Server Health Report</h1>
<div class="sub">Generated: ${SAFE_GENERATED}</div>
<div class="sub">Host: ${SAFE_HOST} · Kernel: ${SAFE_KERNEL}</div>
</header>

<h2>Resource Utilization</h2>
<section class="grid" aria-label="Resource metrics">
<div class="metric"><span>CPU Load Average (1 / 5 / 15 min)</span><strong>${SAFE_LOAD}</strong></div>
<div class="metric"><span>Memory Used</span><strong>${SAFE_MEM_USED} / ${SAFE_MEM_TOTAL} MB</strong><span>${SAFE_MEM_PERCENT}% used</span></div>
<div class="metric"><span>Root Filesystem Usage</span><strong>${SAFE_ROOT_PERCENT}</strong><span>${SAFE_ROOT_USED} used of ${SAFE_ROOT_SIZE}</span></div>
<div class="metric"><span>Process Count</span><strong>${SAFE_PROCESSES}</strong></div>
</section>

<h2>Operating System and Server Details</h2>
<section class="two">
<article class="card">
<h3>Server Information</h3>
<dl>
<dt>Operating System</dt><dd>${SAFE_OS}</dd>
<dt>OS Version</dt><dd>${SAFE_VERSION}</dd>
<dt>Hostname</dt><dd>${SAFE_HOST}</dd>
<dt>IP Address</dt><dd>${SAFE_IP}</dd>
<dt>Uptime</dt><dd>${SAFE_UPTIME}</dd>
</dl>
</article>
<article class="card">
<h3>Storage and Inodes</h3>
<dl>
<dt>Root Device</dt><dd>${SAFE_ROOT_FS}</dd>
<dt>Root Available</dt><dd>${SAFE_ROOT_AVAILABLE}</dd>
<dt>Inode Usage</dt><dd>${SAFE_INODE_PERCENT}</dd>
<dt>Inodes Used</dt><dd>${SAFE_INODE_USED}</dd>
<dt>Total Inodes</dt><dd>${SAFE_INODE_TOTAL}</dd>
</dl>
</article>
</section>

<h2>Largest Directories Scanned</h2>
<article class="card table-wrap">
<table>
<thead><tr><th>Size</th><th>Directory</th></tr></thead>
<tbody>
$(cat "$DIRECTORY_ROWS")
</tbody>
</table>
<p class="muted">Scanned immediate subdirectories under /home, /var/log and /opt where accessible. Permission restrictions may limit results.</p>
</article>
<footer>Linux Server Health Report · Generated by syshealth.sh</footer>
</main>
</body>
</html>
EOF

mv -- "$TEMP_REPORT" "$REPORT_FILE"
chmod 0640 "$REPORT_FILE"

log "Health report generated successfully."
printf 'Report path: %s\n' "$REPORT_FILE"
printf 'Memory usage: %s%%\n' "$MEM_PERCENT"
printf 'Root filesystem usage: %s\n' "$ROOT_PERCENT"
printf 'Inode usage: %s\n' "$INODE_PERCENT"

if (( EUID != 0 )); then
    warn "Script ran as a non-root user. Some directory sizes may be unavailable."
fi

if command -v xdg-open >/dev/null 2>&1 &&
   { [[ -n "${DISPLAY:-}" ]] || [[ -n "${WAYLAND_DISPLAY:-}" ]]; }; then
    xdg-open "$REPORT_FILE" >/dev/null 2>&1 &
else
    log "No graphical desktop detected; open or copy the HTML report manually."
fi

exit 0
