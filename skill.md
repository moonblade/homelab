# Agent Skills

## firefly-api

**Location:** `.agents/skills/firefly-api/`

Interact with the Firefly III personal finance API. Handles searching, creating, updating, and deleting transactions, accounts, categories, and bills.

### Credential Storage

Firefly URL and API token are stored in **macOS Keychain** (not in code):

| Keychain Service | Keychain Account | Value |
|-----------------|-----------------|-------|
| `firefly-url` | `opencode` | Firefly III internal URL |
| `firefly-token` | `opencode` | Firefly III Personal Access Token |

To update credentials:

```bash
# Update URL
security add-generic-password -a "opencode" -s "firefly-url" -w "<new-url>" -U

# Update token
security add-generic-password -a "opencode" -s "firefly-token" -w "<new-token>" -U
```

### Files

| File | Purpose |
|------|---------|
| `SKILL.md` | OpenCode skill definition with instructions and API reference |
| `firefly.sh` | Bash helper script wrapping common Firefly API operations |

### Usage

The skill is auto-discovered by OpenCode. When working with Firefly transactions, the agent loads the skill via `skill({ name: "firefly-api" })` and uses either:

1. **The helper script** for common operations:
   ```bash
   .agents/skills/firefly-api/firefly.sh search "merchant"
   .agents/skills/firefly-api/firefly.sh update-transaction 260 '{"transactions":[{"category_name":"Food"}]}'
   ```

2. **Direct curl** for advanced/custom API calls, retrieving credentials from Keychain first.

### Available Commands

| Command | Description |
|---------|-------------|
| `search <query>` | Search transactions by text |
| `list-transactions [page]` | List recent transactions (50 per page) |
| `get-transaction <id>` | Get a specific transaction |
| `create-withdrawal <desc> <amt> <date> <dest> <cat> [notes]` | Create an expense |
| `create-deposit <desc> <amt> <date> <src> <cat> [notes]` | Create income |
| `create-transfer <desc> <amt> <date> <src> <dest> <cat> [notes]` | Transfer between accounts |
| `update-transaction <id> '<json>'` | Update transaction fields |
| `delete-transaction <id>` | Delete a transaction |
| `list-accounts [type]` | List accounts (asset/expense/revenue) |
| `list-categories` | List all categories |
| `list-bills` | List all bills |
