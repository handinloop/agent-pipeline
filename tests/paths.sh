#!/usr/bin/env bash
# Every default path pattern has cases that must and must not match.
set -euo pipefail
cd "$(dirname "$0")/../starter/.claude"
fail=0
check() { # list path expect(match|no)
  if grep -Eqf "$1" <<< "$2"; then got=match; else got=no; fi
  if [ "$got" != "$3" ]; then echo "FAIL $1: '$2' expected $3, got $got"; fail=1; fi
}
for p in api/payments/charge.go src/billing/plan.ts services/auth/login.go web/authz/policy.ts payment/x.go invoices/a.go \
         infra/main.tf .github/workflows/ci.yml .claude/settings.json CLAUDE.md .mcp.json; do check risk2-paths.txt "$p" match; done
for p in api/queue/worker_concurrency.go src/authors/list.ts docs/billing.md lib/paymentsummary_test.go README.md \
         web/author/page.tsx src/infra_helpers.go; do check risk2-paths.txt "$p" no; done
for p in docs/specs/issue-1.md README.md api/x_test.go test/a.py tests/b.py app/widget_test.dart web/a.test.ts web/b.spec.tsx; do
  check risk0-paths.txt "$p" match; done
for p in api/main.go web/page.tsx app/lib/main.dart; do check risk0-paths.txt "$p" no; done
[ "$fail" = 0 ] && echo "path lists: all cases pass"
exit "$fail"
