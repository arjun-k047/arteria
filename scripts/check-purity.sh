#!/bin/sh
# Fails when grading code could reach the host:
# - a public function in core or model asks its caller for a service, or is missing from the purity test
# - a public function in runner asks for anything but the model, the judge and tasks
set -eu
cd "$(dirname "$0")/.."

status=0
complain() {
    echo "check-purity: $1" >&2
    status=1
}

signatures() {
    blood map --sig "arteria.$1.*" | grep "pub fn arteria\.$1\." || {
        echo "check-purity: found no public functions in $1" >&2
        exit 2
    }
}

covered=0
for package in core model; do
    sigs=$(signatures "$package")
    if echo "$sigs" | grep 'needs {'; then
        complain "the functions above need something from the host"
    fi
    for name in $(echo "$sigs" | sed "s/.*pub fn arteria\.$package\.\([A-Za-z0-9_.]*\).*/\1/"); do
        covered=$((covered + 1))
        grep -Eq "(= |=> )$name(\(|\$)" "$package/src/purity_tests.blood" ||
            complain "$name is missing from $package/src/purity_tests.blood"
    done
done

sigs=$(signatures runner)
needs=$(echo "$sigs" | grep -o 'needs {[^}]*}' | sed 's/needs {//; s/}//' | tr ',' '\n' | tr -d ' ' | sort -u)
for service in $needs; do
    case "$service" in
        arteria.model.Model | arteria.model.Judge | std.tasks.Tasks) ;;
        *) complain "a runner function needs $service" ;;
    esac
done

[ "$status" -eq 0 ] && echo "ok: $covered pure functions covered, runner needs only the model, the judge and tasks"
exit "$status"
