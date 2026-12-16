#!/usr/bin/env bash
# Generates a Markdown Payment Ledger Audit Report from CSV batches.
# Usage: scripts/generate_ledger.sh [target_dir]   (default: batches)

target_dir="${1:-batches}"
maintainer_id="231008934"
high_value_limit=700

if [[ ! -d "$target_dir" ]]; then
  echo "Error: directory '$target_dir' does not exist." >&2
  exit 1
fi

csv_files=("$target_dir"/*.csv)
if [[ ! -e "${csv_files[0]}" ]]; then
  echo "Error: no .csv files found in '$target_dir'." >&2
  exit 1
fi

declare -A cat_tx
declare -A cat_approved
declare -A cat_issues
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount || [[ -n "$tx_id" ]]; do
    amount="${amount%$'\r'}"
    [[ -z "$tx_id" ]] && continue
    if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
      echo "Warning: skipping invalid row in '$filepath': $tx_id" >&2
      continue
    fi
    amount=$((10#$amount))

    total_tx=$((total_tx + 1))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))

    if [[ "$status" == 'APPROVED' ]]; then
      approved_volume=$((approved_volume + amount))
      cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
    fi

    if [[ "$status" == 'FLAGGED' || "$status" == 'DECLINED' ]]; then
      total_issues=$((total_issues + 1))
      cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
    fi

    if (( amount > high_value_limit )); then
      high_value_tx=$((high_value_tx + 1))
    fi
  done < "$filepath"
done

echo "# Payment Ledger Audit Report"
echo "- Maintainer ID: $maintainer_id"
echo "- Total Transactions: $total_tx"
echo "- Approved Volume: \$$approved_volume"
echo "- Flagged or Declined: $total_issues"
echo "- High-Value Transactions (>\$$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"
for cat in "${!cat_tx[@]}"; do
  issues=${cat_issues["$cat"]:-0}
  approved=${cat_approved["$cat"]:-0}
  if (( issues > 0 )); then
    label="[REVIEW]"
  else
    label="[CLEAR]"
  fi
  echo "- $cat: ${cat_tx[$cat]} transactions (\$$approved approved, $issues issues) $label"
done | LC_ALL=C sort
CARD_NUMBER=4111-2222-3333-4444
