<div align="center">

# Vancelian Vaults

ERC-4626 bearer-token vaults — Vancelian on-chain layer

![Network](https://img.shields.io/badge/Network-Base_Sepolia-0052FF?style=flat-square)
![License](https://img.shields.io/badge/License-Apache_2.0-green?style=flat-square)
![Solidity](https://img.shields.io/badge/Solidity-0.8.24-363636?style=flat-square)

</div>

---

> ⚠️ **Testnet only.** This repository hosts the first iteration of Vancelian's on-chain vault layer. Contracts are unaudited, deployed on Base Sepolia, and intended for experimentation only. Do not bridge mainnet capital here.

## What this is

A minimal ERC-4626 vault where:

- Users deposit a stablecoin (USDC on Base Sepolia) and receive vault shares (`vUSDt`).
- A `MANAGER_ROLE` can pull assets off-chain to deploy them in a yield strategy.
- Yield is reflected on-chain by the manager calling `accrueYield(amount)` — the share price grows.
- Access is gated by a KYC allowlist (toggleable for testnet experimentation).

This is the **product layer**. Wallets (Privy / smart wallet AA) and KYC issuance live elsewhere.

## Stack

- **Solidity 0.8.24** + **OpenZeppelin 5.x**
- **Foundry** for tests / fuzz / invariants
- **Hardhat (TypeScript)** for deploy and Basescan verification
- **Base Sepolia** (chainId 84532)

## Prerequisites

- Node.js 20+
- [Foundry](https://book.getfoundry.sh/getting-started/installation) (`curl -L https://foundry.paradigm.xyz | bash && foundryup`)

## Setup

```bash
git clone https://github.com/Automata-France/vancelian-vaults.git
cd vancelian-vaults
npm install
forge install foundry-rs/forge-std --no-commit
cp .env.example .env   # fill in DEPLOYER_PK + BASESCAN_API_KEY
```

## Build & test

```bash
npm run build      # forge build + hardhat compile
npm run test       # forge test -vv
npm run test:gas   # gas report
```

## Deploy to Base Sepolia

1. Fund the deployer with Base Sepolia ETH — faucets: [Coinbase](https://www.coinbase.com/faucets/base-ethereum-sepolia-faucet), [Alchemy](https://www.alchemy.com/faucets/base-sepolia).
2. Get testnet USDC — [Circle faucet](https://faucet.circle.com/).
3. Deploy:

```bash
npm run deploy:base-sepolia
```

The deployment writes `deployments/baseSepolia.json` and (if `BASESCAN_API_KEY` is set) verifies the contract on [sepolia.basescan.org](https://sepolia.basescan.org).

## Contract surface

| Function | Role | What it does |
|---|---|---|
| `deposit / mint / withdraw / redeem` | KYC'd user | Standard ERC-4626 entry points. KYC enforced on `deposit`/`mint`. |
| `setKycRequired(bool)` | Admin | Toggle KYC gating (set `false` for fully-open testnet runs). |
| `grantRole(KYC_ROLE, addr)` | Admin | Whitelist a user. |
| `pause / unpause` | Admin | Block all deposits/withdrawals (incident response). |
| `pullAssets(to, amount)` | Manager | Move idle assets off-chain to a yield strategy. |
| `repayAssets(amount)` | Manager | Return principal to the vault. |
| `accrueYield(amount)` | Manager | Push yield back — increases share price. |

## What's intentionally NOT here (yet)

- No **proxy / upgradeability** — single immutable deploy. Future versions will use UUPS once the surface is stable.
- No **multisig admin** — the deployer is admin. Production will hand admin to a Safe.
- No **off-chain assets accounting** — `totalAssets()` returns only the on-chain balance. Pulled-but-not-yet-repaid capital is not reflected, so share price drops when the manager pulls and rises again on `repayAssets` / `accrueYield`. A future iteration should track outstanding via a manager-attested oracle.
- No **withdrawal queue / liquidity buffer** — withdrawals are first-come-first-served against on-chain liquidity.
- No **fees** — no management or performance fee logic in this jet.

## Security posture

This is a learning artifact, not an audited product. Before any mainnet consideration:

1. External audit (Spearbit / OpenZeppelin / Trail of Bits).
2. UUPS proxy + Safe-controlled admin.
3. Off-chain assets accounting with attestation.
4. Withdrawal queue & liquidity buffer.
5. Slither + Mythril in CI as a gate.

## License

Apache-2.0
