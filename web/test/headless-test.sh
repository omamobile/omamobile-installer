#!/bin/bash
# SPDX-License-Identifier: MIT
# web/headless.sh with a stand-in for the browser and no server: it starts the
# browser again only when its network service crashed before the page was asked
# for. A page that was asked for and sends nothing is not tried again.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
. "$here/../headless.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The stand-in: start N does what line N of $STANDIN/plan says
export STANDIN
cat >"$tmp/browser" <<'B'
#!/bin/bash
echo start >>"$STANDIN/starts"
case $(sed -n "$(wc -l <"$STANDIN/starts")p" "$STANDIN/plan") in
  works) echo '127.0.0.1 - - [] "GET / HTTP/1.1" 200 -' >>"$STANDIN/server.log"
         echo 'selftest-result {"pass": true}' >>"$STANDIN/server.log" ;;
  crash) echo "ERROR: Network service crashed or was terminated, restarting service." ;;
  crash-then-works) echo "ERROR: Network service crashed or was terminated, restarting service."; sleep 2
         echo '127.0.0.1 - - [] "GET / HTTP/1.1" 200 -' >>"$STANDIN/server.log"; sleep 4
         echo 'selftest-result {"pass": true}' >>"$STANDIN/server.log" ;;
  crash-in-page) echo '127.0.0.1 - - [] "GET / HTTP/1.1" 200 -' >>"$STANDIN/server.log"
         echo "ERROR: Network service crashed or was terminated, restarting service." ;;
  silent) ;;
esac
exec sleep 120
B
chmod +x "$tmp/browser"

# expect WHAT STARTS RESULT PLAN..., run side by side: most of it is waiting
expect() {
  local what=$1 starts=$2 want=$3 n; shift 3
  STANDIN=$(mktemp -d "$tmp/run.XXXX")
  printf '%s\n' "$@" >"$STANDIN/plan"; echo "http://127.0.0.1:1/" >"$STANDIN/server.log"
  headless_run "$tmp/browser" http://127.0.0.1:1/ "$STANDIN" 2>/dev/null
  n=$(wc -l <"$STANDIN/starts")
  kill "$chrome" 2>/dev/null || true; wait "$chrome" 2>/dev/null || true
  if [[ $n == "$starts" && $result == "$want" ]]; then echo "ok - $what"
  else echo "not ok - $what: $n starts, result '$result'"; return 1; fi
}
pass='{"pass": true}'
HEADLESS_TENTHS=120
pids=()
expect "a browser that works is started once" 1 "$pass" works & pids+=($!)
expect "after a crash before the page, it is started again" 2 "$pass" crash works & pids+=($!)
expect "three crashes are the end" 3 "" crash crash crash works & pids+=($!)
expect "a browser that recovers by itself is left alone" 1 "$pass" crash-then-works works & pids+=($!)
expect "a crash once the page was asked for is not tried again" 1 "" crash-in-page works & pids+=($!)
expect "a browser that is only silent is not tried again" 1 "" silent works & pids+=($!)
bad=0
for p in "${pids[@]}"; do wait "$p" || bad=1; done
exit "$bad"
