#!/usr/bin/env bash
# The published image leaves fullnode.conf unclosed and appends a brace on every
# start. A second start then has an extra brace and the full node exits.
# Close the object once, and leave an already closed file alone.
if [[ "${preapprove}" != '' ]]; then
  while IFS=',' read -ra ADDR; do
    for i in "${ADDR[@]}"; do
      echo "  ${i/:/ = }" >> /tron/FullNode/fullnode.conf
    done
  done <<< "$preapprove"
fi
last=$(tail -n 1 /tron/FullNode/fullnode.conf | tr -d '[:space:]')
if [[ "$last" != "}" ]]; then
  echo "}" >> /tron/FullNode/fullnode.conf
fi
