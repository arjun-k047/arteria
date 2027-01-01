#!/bin/sh
# Fails when a public function in core is missing from the purity test, or asks its caller for a
# service.
set -eu
cd "$(dirname "$0")/.."

sigs=$(blood map --sig 'arteria.core.*' | grep 'pub fn arteria\.core\.') || {
    echo "check-purity: found no public functions in core" >&2
    exit 2
}
status=0
if echo "$sigs" | grep 'needs {'; then
    echo "check-purity: the functions above need something from the host" >&2
    status=1
fi
for name in $(echo "$sigs" | sed 's/.*pub fn arteria\.core\.\([A-Za-z0-9_.]*\).*/\1/'); do
    if ! grep -Eq "(= |=> )$name(\(|\$)" core/src/purity_tests.blood; then
        echo "check-purity: $name is missing from core/src/purity_tests.blood" >&2
        status=1
    fi
done
[ "$status" -eq 0 ] && echo "ok: $(echo "$sigs" | wc -l) public functions covered"
exit "$status"
