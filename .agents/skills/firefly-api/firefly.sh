#!/usr/bin/env bash
set -euo pipefail

# Firefly III API helper — credentials from macOS Keychain
FIREFLY_URL=$(security find-generic-password -a "opencode" -s "firefly-url" -w)
FIREFLY_TOKEN=$(security find-generic-password -a "opencode" -s "firefly-token" -w)

AUTH=(-H "Authorization: Bearer $FIREFLY_TOKEN" -H "Accept: application/vnd.api+json")
JSON=(-H "Content-Type: application/json")

api_get()  { curl -s "$FIREFLY_URL/api/v1/$1" "${AUTH[@]}"; }
api_post() { curl -s -X POST "$FIREFLY_URL/api/v1/$1" "${AUTH[@]}" "${JSON[@]}" -d "$2"; }
api_put()  { curl -s -X PUT "$FIREFLY_URL/api/v1/$1" "${AUTH[@]}" "${JSON[@]}" -d "$2"; }
api_del()  { curl -s -X DELETE "$FIREFLY_URL/api/v1/$1" "${AUTH[@]}"; }

# Pretty-print transaction list from JSON response
print_transactions() {
  python3 -c "
import sys, json
d = json.load(sys.stdin)
data = d.get('data', d) if isinstance(d.get('data'), list) else [d.get('data', d)]
for e in data:
    if not e: continue
    attrs = e.get('attributes', e)
    for t in attrs.get('transactions', []):
        notes = f' | {t[\"notes\"]}' if t.get('notes') else ''
        print(f'  ID: {e[\"id\"]} | {t[\"date\"][:10]} | {t[\"type\"]} | {t[\"amount\"]} | {t[\"description\"]} | cat: {t[\"category_name\"]}{notes}')
" 2>/dev/null
}

case "${1:-help}" in
  search)
    api_get "search/transactions?query=${2:?usage: search <query>}" | print_transactions
    ;;

  list-transactions)
    api_get "transactions?limit=50&page=${2:-1}" | print_transactions
    ;;

  get-transaction)
    api_get "transactions/${2:?usage: get-transaction <id>}" | print_transactions
    ;;

  create-withdrawal)
    # args: description amount date destination category [notes]
    desc="${2:?}" amt="${3:?}" date="${4:?}" dest="${5:?}" cat="${6:?}" notes="${7:-}"
    payload="{\"transactions\":[{\"type\":\"withdrawal\",\"description\":\"$desc\",\"amount\":\"$amt\",\"date\":\"$date\",\"destination_name\":\"$dest\",\"category_name\":\"$cat\""
    [ -n "$notes" ] && payload+=",\"notes\":\"$notes\""
    payload+="}]}"
    api_post "transactions" "$payload" | print_transactions
    ;;

  create-deposit)
    # args: description amount date source category [notes]
    desc="${2:?}" amt="${3:?}" date="${4:?}" src="${5:?}" cat="${6:?}" notes="${7:-}"
    payload="{\"transactions\":[{\"type\":\"deposit\",\"description\":\"$desc\",\"amount\":\"$amt\",\"date\":\"$date\",\"source_name\":\"$src\",\"destination_name\":\"ICICI Bank\",\"category_name\":\"$cat\""
    [ -n "$notes" ] && payload+=",\"notes\":\"$notes\""
    payload+="}]}"
    api_post "transactions" "$payload" | print_transactions
    ;;

  create-transfer)
    # args: description amount date source_account dest_account category [notes]
    desc="${2:?}" amt="${3:?}" date="${4:?}" src="${5:?}" dest="${6:?}" cat="${7:?}" notes="${8:-}"
    payload="{\"transactions\":[{\"type\":\"transfer\",\"description\":\"$desc\",\"amount\":\"$amt\",\"date\":\"$date\",\"source_name\":\"$src\",\"destination_name\":\"$dest\",\"category_name\":\"$cat\""
    [ -n "$notes" ] && payload+=",\"notes\":\"$notes\""
    payload+="}]}"
    api_post "transactions" "$payload" | print_transactions
    ;;

  update-transaction)
    api_put "transactions/${2:?usage: update-transaction <id> <json>}" "${3:?}" | print_transactions
    ;;

  delete-transaction)
    api_del "transactions/${2:?usage: delete-transaction <id>}"
    echo "Deleted transaction $2"
    ;;

  list-accounts)
    type="${2:-asset}"
    api_get "accounts?type=$type&limit=50" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for e in d.get('data', []):
    a = e['attributes']
    bal = a.get('current_balance', '?')
    print(f'  ID: {e[\"id\"]} | {a[\"name\"]} | {a[\"type\"]} | balance: {bal}')
" 2>/dev/null
    ;;

  list-categories)
    api_get "categories?limit=50" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for e in d.get('data', []):
    print(f'  ID: {e[\"id\"]} | {e[\"attributes\"][\"name\"]}')
" 2>/dev/null
    ;;

  list-bills)
    api_get "bills?limit=50" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for e in d.get('data', []):
    b = e['attributes']
    print(f'  ID: {e[\"id\"]} | {b[\"name\"]} | {b[\"amount_min\"]}-{b[\"amount_max\"]} | {b[\"repeat_freq\"]}')
" 2>/dev/null
    ;;

  help|*)
    echo "Usage: $0 <command> [args...]"
    echo ""
    echo "Commands:"
    echo "  search <query>                                          Search transactions"
    echo "  list-transactions [page]                                List recent transactions"
    echo "  get-transaction <id>                                    Get transaction details"
    echo "  create-withdrawal <desc> <amt> <date> <dest> <cat> [notes]"
    echo "  create-deposit <desc> <amt> <date> <source> <cat> [notes]"
    echo "  create-transfer <desc> <amt> <date> <src> <dest> <cat> [notes]"
    echo "  update-transaction <id> '<json>'                        Update transaction"
    echo "  delete-transaction <id>                                 Delete transaction"
    echo "  list-accounts [asset|expense|revenue]                   List accounts"
    echo "  list-categories                                         List categories"
    echo "  list-bills                                              List bills"
    ;;
esac
