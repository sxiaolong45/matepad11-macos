#!/bin/sh
# Read-only Android evidence collector for the macOS/arm64e prerequisite record.
# It prints to stdout and does not write to the tablet or save identifiers such
# as the Android serial number.

set -u

ADB=${ADB:-adb}
if ! command -v "$ADB" >/dev/null 2>&1; then
  printf 'adb not found; install Android platform-tools or set ADB=/path/to/adb.\n' >&2
  exit 127
fi

state=$($ADB get-state 2>/dev/null) || {
  printf 'No authorized ADB device. Connect and unlock the tablet, enable USB debugging, and accept its debugging prompt.\n' >&2
  exit 2
}
if [ "$state" != device ]; then
  printf 'ADB device is not ready (state: %s).\n' "$state" >&2
  exit 2
fi

section() {
  printf '\n## %s\n' "$1"
  shift
  "$ADB" shell "$@" 2>&1 || printf '[unavailable: command failed]\n'
}

section 'Device and firmware' sh -c '
  for key in ro.product.model ro.product.device ro.board.platform ro.hardware \
             ro.build.version.release ro.build.version.sdk ro.build.fingerprint; do
    printf "%s=" "$key"
    getprop "$key"
  done
'

section 'Kernel and page size' sh -c '
  uname -a
  getconf PAGE_SIZE 2>/dev/null || printf "PAGE_SIZE unavailable\n"
'

section 'CPU topology and identification' sh -c '
  for name in present possible online; do
    path="/sys/devices/system/cpu/$name"
    if [ -r "$path" ]; then
      printf "%s=" "$name"
      cat "$path"
    fi
  done
  for cpu in /sys/devices/system/cpu/cpu[0-9]*; do
    [ -d "$cpu" ] || continue
    id=${cpu##*cpu}
    printf "cpu%s" "$id"
    for reg in midr_el1 revidr_el1 aidr_el1; do
      path="$cpu/regs/identification/$reg"
      if [ -r "$path" ]; then
        printf " %s=" "$reg"
        cat "$path"
      fi
    done
    printf "\\n"
  done
'

section 'Device tree identity' sh -c '
  if [ -r /proc/device-tree/model ]; then
    printf "model="
    tr "\\000" " " < /proc/device-tree/model
    printf "\\n"
  else
    printf "/proc/device-tree/model unavailable\n"
  fi
  if [ -r /proc/device-tree/compatible ]; then
    printf "compatible=\\n"
    tr "\\000" "\\n" < /proc/device-tree/compatible
  else
    printf "/proc/device-tree/compatible unavailable\n"
  fi
'

section 'Userspace-visible CPU features' sh -c '
  if [ -r /proc/cpuinfo ]; then
    cat /proc/cpuinfo
  else
    printf "/proc/cpuinfo unavailable\n"
  fi
'

printf '\nThis report is read-only Android evidence. It cannot establish EL1 PAC key access or whether PAC instructions trap; those checks require the separate UniXNU EL1 probe.\n'
