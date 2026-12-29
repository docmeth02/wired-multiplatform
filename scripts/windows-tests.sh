#!/bin/bash
# Runs the tests of libwired on the Windows test machine, after windows-libwired.sh libwired libwired-tests: windows-tests.sh [ctest options]
"$(dirname "$0")/windows-bash.sh" "$@" <<'P'
cd /c/b/wired-build || exit 1
[ -x libwired/test/libwired-tests.exe ] || { echo "the tests are not built"; exit 1; }
export PATH=/c/b/wired-build/libwired:$PATH
ctest -j 4 -E '^(integration|client|wired-parts)$' --timeout 20 --output-on-failure "$@" > /c/b/ctest.log 2>&1
echo "ctest: $?"
grep -A60 'tests passed' /c/b/ctest.log
P
