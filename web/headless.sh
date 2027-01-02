# SPDX-License-Identifier: MIT
# shellcheck shell=bash
# Sourced by web/selftest.sh and web/preview-test.sh: opens the page in a
# headless Chromium and waits for the result it posts to web/serve.py.
#
# Chromium's network service can die while the browser starts, seen on CI's
# runner. The browser then stays up and never asks the server for the page, so
# no result ever comes. Only for that, a crash in the browser's log and no
# request in the server's, the browser is started again, twice at most. Once
# the page has been asked for, a missing result is the page's and stays a
# failure.

# headless_run BROWSER URL WORK: the server's log is WORK/server.log. Sets
# $result, empty when none came, and $chrome, the browser's process. The last
# start's log is WORK/browser.log, an earlier one's WORK/browser.log.N.
headless_run() {
  local browser=$1 url=$2 work=$3 start dead hide=()
  if command -v bwrap >/dev/null && bwrap --dev-bind / / --dev /dev true 2>/dev/null; then
    hide=(bwrap --die-with-parent --dev-bind / / --dev /dev --tmpfs /sys/bus/usb --tmpfs /run/udev --)
  fi
  result=
  for start in 1 2 3; do
    : >"$work/browser.log"
    "${hide[@]}" "$browser" --headless=new --no-first-run --disable-gpu --no-sandbox \
      --disable-blink-features=WebUSB --user-data-dir="$work/profile$start" \
      --host-resolver-rules='MAP * ~NOTFOUND, EXCLUDE 127.0.0.1' \
      --disable-background-networking --disable-component-update --disable-sync \
      --disable-domain-reliability --no-default-browser-check --no-pings \
      "$url" >>"$work/browser.log" 2>&1 &
    chrome=$!
    dead=0
    for _ in $(seq "${HEADLESS_TENTHS:-600}"); do
      if grep -q "^selftest-result" "$work/server.log"; then
        result=$(sed -n 's/^selftest-result //p' "$work/server.log" | head -1)
        return
      fi
      # 5 s for the restarted service to ask for the page after all
      if ! grep -q '"GET ' "$work/server.log" && grep -q "Network service crashed" "$work/browser.log"; then
        dead=$((dead + 1))
        (( dead < 50 )) || break
      fi
      sleep 0.1
    done
    (( dead >= 50 )) || return 0
    echo "the browser's network service crashed before it asked for the page (start $start of 3)" >&2
    kill "$chrome" 2>/dev/null || true
    for _ in $(seq 50); do kill -0 "$chrome" 2>/dev/null || break; sleep 0.1; done
    kill -KILL "$chrome" 2>/dev/null || true
    wait "$chrome" 2>/dev/null || true
    (( start == 3 )) || mv "$work/browser.log" "$work/browser.log.$start"
  done
}
