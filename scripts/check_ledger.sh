#!/usr/bin/env bash
# 5-Phase CI Quality Gate for the Payment Ledger project.

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

failures=0

fail() {
  echo "[FAIL] $1" >&2
  failures=$((failures + 1))
}

pass() {
  echo "[PASS] $1"
}

# Phase 1 - Structure
check_structure() {
  echo "=== Phase 1: Structure ==="
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then pass "Directory exists: $dir"; else fail "Missing directory: $dir"; fi
  done
  if [[ -f tests/expected_output.txt ]]; then
    pass "File exists: tests/expected_output.txt"
  else
    fail "Missing file: tests/expected_output.txt"
  fi
}

# Phase 2 - Script hygiene & syntax
check_scripts() {
  echo "=== Phase 2: Script Hygiene & Syntax ==="
  local script first_line
  local found=0
  for script in scripts/*.sh; do
    [[ -e "$script" ]] || continue
    found=1
    first_line="$(head -n 1 "$script")"
    first_line="${first_line%$'\r'}"
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "Shebang OK: $script"
    else
      fail "Bad or missing shebang: $script"
    fi
    if [[ -x "$script" ]]; then pass "Executable: $script"; else fail "Not executable: $script"; fi
    if bash -n "$script" 2>/dev/null; then
      pass "Syntax OK: $script"
    else
      fail "Syntax error: $script"
    fi
  done
  if (( found == 0 )); then fail "No shell scripts found in scripts/"; fi
}

# Phase 3 - Secret scan
check_secrets() {
  echo "=== Phase 3: Secret Scan ==="
  local hits
  hits="$(grep -rnE --exclude='check_ledger.sh' 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ 2>/dev/null)"
  if [[ -n "$hits" ]]; then
    fail "Possible secret found:"
    echo "$hits" >&2
  else
    pass "No secret markers found in batches/ and scripts/"
  fi
}

# Phase 4 - CSV schema validation
check_batches() {
  echo "=== Phase 4: CSV Schema Validation ==="
  local file tx_id category status amount extra line_no
  local csv_files=(batches/*.csv)
  if [[ ! -e "${csv_files[0]}" ]]; then
    fail "No CSV files found in batches/"
    return
  fi
  for file in "${csv_files[@]}"; do
    if [[ ! -s "$file" ]]; then
      fail "Empty CSV file: $file"
      continue
    fi
    line_no=0
    local before=$failures
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      line_no=$((line_no + 1))
      amount="${amount%$'\r'}"
      extra="${extra%$'\r'}"
      if [[ -z "$tx_id" || -z "$category" ]]; then
        fail "$file:$line_no missing tx_id or category"
      elif [[ -n "$extra" ]]; then
        fail "$file:$line_no has more than 4 columns"
      elif [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$file:$line_no invalid status '$status'"
      elif [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$file:$line_no amount is not a positive integer: '$amount'"
      elif (( ${#amount} > 15 )) || (( 10#$amount <= 0 )); then
        fail "$file:$line_no amount must be greater than zero (and reasonably sized): '$amount'"
      fi
    done < "$file"
    if (( failures == before )); then pass "All rows valid: $file"; fi
  done
}

# Phase 5 - Functional test
check_functional_test() {
  echo "=== Phase 5: Functional Test ==="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    pass "Generated report matches tests/expected_output.txt"
  else
    fail "Functional test: report differs from tests/expected_output.txt"
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
