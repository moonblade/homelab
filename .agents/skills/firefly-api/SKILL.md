---
name: firefly-api
description: Interact with Firefly III personal finance API — search, create, update, and delete transactions, accounts, categories, and bills. Credentials are stored in macOS Keychain.
---

## Overview

This skill provides instructions for interacting with the Firefly III API. Credentials are stored securely in macOS Keychain (not in code or env files).

## Authentication

Retrieve credentials from macOS Keychain before every API call:

```bash
FIREFLY_URL=$(security find-generic-password -a "opencode" -s "firefly-url" -w)
FIREFLY_TOKEN=$(security find-generic-password -a "opencode" -s "firefly-token" -w)
```

Then use them in curl:

```bash
curl -s "$FIREFLY_URL/api/v1/<endpoint>" \
  -H "Authorization: Bearer $FIREFLY_TOKEN" \
  -H "Accept: application/vnd.api+json"
```

For POST/PUT, add `-H "Content-Type: application/json" -d '<json>'`.

## Helper Script

Use the helper script at `.agents/skills/firefly-api/firefly.sh` for common operations:

```bash
# Search transactions
.agents/skills/firefly-api/firefly.sh search "query text"

# List transactions (recent 50)
.agents/skills/firefly-api/firefly.sh list-transactions

# Get a specific transaction
.agents/skills/firefly-api/firefly.sh get-transaction <id>

# Create a withdrawal (expense)
.agents/skills/firefly-api/firefly.sh create-withdrawal "<description>" <amount> "<date>" "<destination>" "<category>" "[notes]"

# Create a deposit (income)
.agents/skills/firefly-api/firefly.sh create-deposit "<description>" <amount> "<date>" "<source>" "<category>" "[notes]"

# Create a transfer (between own accounts)
.agents/skills/firefly-api/firefly.sh create-transfer "<description>" <amount> "<date>" "<source_account>" "<dest_account>" "<category>" "[notes]"

# Update transaction category/notes
.agents/skills/firefly-api/firefly.sh update-transaction <id> '{"transactions":[{"category_name":"Food","notes":"lunch"}]}'

# Delete a transaction
.agents/skills/firefly-api/firefly.sh delete-transaction <id>

# List accounts
.agents/skills/firefly-api/firefly.sh list-accounts [asset|expense|revenue]

# List categories
.agents/skills/firefly-api/firefly.sh list-categories

# List bills
.agents/skills/firefly-api/firefly.sh list-bills
```

## Common Patterns

### Searching and Categorizing Transactions

```bash
# Search for uncategorized transactions
.agents/skills/firefly-api/firefly.sh search "merchant name"

# Update with category
.agents/skills/firefly-api/firefly.sh update-transaction 260 '{"transactions":[{"category_name":"Shopping"}]}'
```

### Batch Updates

When updating multiple transactions, chain calls sequentially:

```bash
for id_payload in "260|Shopping|" "259|Misc|Moving houses" "258|Food|"; do
  IFS='|' read -r id cat notes <<< "$id_payload"
  json="{\"transactions\":[{\"category_name\":\"$cat\""
  [ -n "$notes" ] && json+=",\"notes\":\"$notes\""
  json+="}]}"
  .agents/skills/firefly-api/firefly.sh update-transaction "$id" "$json"
done
```

## Key Account Names

These must match exactly in Firefly:
- **ICICI Bank** — primary savings (XX687)
- **HDFC Bank** — secondary savings
- **ICICI Credit Card** — credit card (XX9006)
- **Pluxee** — meal card
- **Vested** — US stock investments
- **Zerodha Kite** — Indian stock investments
- **Coin/Mutual Funds** — mutual fund SIPs
- **EPFO** — provident fund

## Common Categories

Shopping, Food, Misc, Vehicle, Family, Investments, Subscriptions, Utilities, Medical, Travel, Rent

## API Reference

Full Firefly III API docs: https://api-docs.firefly-iii.org/

Key endpoints:
- `GET /api/v1/transactions` — list transactions
- `POST /api/v1/transactions` — create transaction
- `PUT /api/v1/transactions/{id}` — update transaction
- `DELETE /api/v1/transactions/{id}` — delete transaction
- `GET /api/v1/search/transactions?query=X` — search
- `GET /api/v1/accounts?type=asset` — list accounts
- `GET /api/v1/categories` — list categories
- `GET /api/v1/bills` — list bills
