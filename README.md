# cairo-contract-lab

A small Cairo / Starknet contract lab: a pausable, owner-controlled vault
*ledger* with per-account `u256` balances, events, and unit tests.

## Honest scope — read this first

- **Accounting only.** `deposit` / `withdraw` move numbers in contract
  storage and emit events. The contract does **not** custody ERC-20, STRK,
  or ETH, and a recorded balance is not backed by any asset held by the
  contract. Do not deploy this as a real vault or point users at it.
- **Not audited, not deployed.** This is a learning / portfolio lab. It has
  never been deployed to Starknet mainnet or a testnet by this repo.
- **Single owner.** `pause`, `unpause`, and `transfer_ownership` are
  owner-only. There is no multisig, timelock, or role system.

## What's inside

| File | Contents |
| --- | --- |
| `Scarb.toml` | Package manifest, Cairo edition `2024_07`, `starknet` dependency, Starknet contract target (Sierra + CASM) |
| `src/lib.cairo` | `IVault` interface (`#[starknet::interface]`) and the `Vault` contract (`#[starknet::contract]`) |
| `src/tests.cairo` | 9 unit tests using Starknet's built-in test utilities |

Contract surface (`IVault`):

- Views: `owner()`, `is_paused()`, `total_deposits()`, `balance_of(account)`
- Writes: `deposit(amount)`, `withdraw(amount)` — caller-scoped, zero amount
  and over-withdrawal panic, both blocked while paused
- Owner-only: `pause()`, `unpause()`, `transfer_ownership(new_owner)`
  (zero-address owner / new owner rejected)
- Storage: `owner: ContractAddress`, `paused: bool`,
  `total_deposits: u256`, `balances: Map<ContractAddress, u256>`
- Events: `Deposited`, `Withdrawn`, `Paused`, `Unpaused`,
  `OwnershipTransferred` (account / owner fields are `#[key]`)

Invariant the tests check: `total_deposits` always equals the sum of
individual balances across deposits and withdrawals, and one account's
withdrawal never touches another account's balance.

## Build and test

Requires [Scarb](https://docs.swmansion.com/scarb/). Then:

```sh
scarb build
scarb test
```

The tests use only built-in utilities
(`Vault::contract_state_for_testing()` and
`starknet::testing::set_caller_address`) — no snforge, devnet, or network
deployment is involved. They cover constructor state, deposit/withdraw
accounting for two accounts, zero-amount and over-withdrawal panics,
pause blocking deposits, non-owner pause rejection, and ownership transfer
(including the old owner losing pause rights).

## Verification status

Verified locally on 2026-12-23 with **scarb 2.22.0** (Cairo 2.22.0,
Sierra 1.10.0):

- `scarb build` — passes.
- `scarb test` — **9 passed, 0 failed.**
- `scarb fmt` — applied.

Caveats, so the status above is not overstated:

- The package keeps Cairo edition `2024_07` as specified for this lab, but
  the `starknet` / `cairo_test` dependencies are pinned to `2.22.0` to match
  the toolchain it was actually verified with. It was **not** verified with
  a 2024-era Scarb (2.9.x): that toolchain would need matching `2.9.x`
  dependency pins, the older `[target.starknet-contract]` manifest form,
  and no `cairo_test` dev-dependency.
- Current Scarb prints a deprecation warning for `scarb cairo-test` and
  recommends migrating to
  [snforge](https://foundry-rs.github.io/starknet-foundry/). That migration
  has not been done here; the built-in runner still executes the suite.
- No deployment, fork, or integration test against a live Starknet network
  has been run.

## License

MIT — see [LICENSE](LICENSE).
