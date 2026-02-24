# BeautyProof

A Stacks smart contract that anchors cosmetic ingredient lists and clinical testing data on-chain, enabling cryptographic verification of product claims. Manufacturers register products with SHA-256 hashes of their ingredient and formulation documents, link those products to completed clinical trials, and submit marketing claims that accredited auditors vote to verify or dispute.

---

## Features

- **Manufacturer registry** — Contract owner onboards and deactivates verified cosmetic manufacturers.
- **Auditor registry** — Contract owner onboards and deactivates accredited testing laboratories.
- **Product anchoring** — Manufacturers register products with on-chain SHA-256 hashes of ingredient lists and formulation/safety data sheets.
- **Per-product ingredient ledger** — Individual INCI-named ingredient entries (with CAS number, concentration, function, and safety flag) are stored in indexed slots per product.
- **Clinical trial lifecycle** — Trials move through Pending → Ongoing → Completed (or Retracted), with protocol and results hashes anchored at each stage.
- **Claim verification workflow** — Manufacturers submit marketing claims backed by completed trials; auditors cast one-time votes; anyone can finalize the outcome.
- **Cryptographic hash verification** — Read-only functions let any party verify whether a local document matches the on-chain anchor hash.

---

## Contract Functions

### Admin

#### `register-manufacturer`
| Parameter | Type | Description |
|-----------|------|-------------|
| `addr` | `principal` | Stacks address of the manufacturer |
| `name` | `string-ascii 128` | Legal company name |
| `country` | `string-ascii 64` | Country of registration |

Registers a new manufacturer. Only the contract owner may call this. Fails if the address is already registered or the name is empty.

---

#### `deactivate-manufacturer`
| Parameter | Type | Description |
|-----------|------|-------------|
| `addr` | `principal` | Address of the manufacturer to deactivate |

Sets the manufacturer's `active` flag to `false`. Only the contract owner may call this.

---

#### `register-auditor`
| Parameter | Type | Description |
|-----------|------|-------------|
| `addr` | `principal` | Stacks address of the auditor/lab |
| `name` | `string-ascii 128` | Lab or organization name |
| `accreditation` | `string-ascii 128` | Accreditation body and reference number |

Registers a new auditor. Only the contract owner may call this.

---

#### `deactivate-auditor`
| Parameter | Type | Description |
|-----------|------|-------------|
| `addr` | `principal` | Address of the auditor to deactivate |

Sets the auditor's `active` flag to `false`. Only the contract owner may call this.

---

### Products

#### `register-product`
| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | `string-ascii 128` | Product name |
| `batch` | `string-ascii 64` | Batch or lot identifier |
| `ingredient-hash` | `buff 32` | SHA-256 digest of the full ingredient list document |
| `formulation-hash` | `buff 32` | SHA-256 digest of the formulation/safety data sheet |

Registers a new cosmetic product and returns its auto-assigned `product-id`. Caller must be a registered active manufacturer.

---

#### `update-product-hashes`
| Parameter | Type | Description |
|-----------|------|-------------|
| `product-id` | `uint` | ID of the product to update |
| `ingredient-hash` | `buff 32` | New SHA-256 digest of the ingredient list |
| `formulation-hash` | `buff 32` | New SHA-256 digest of the formulation document |

Replaces the on-chain document hashes when a formulation revision occurs. Only the product's registered manufacturer may call this.

---

#### `update-product-status`
| Parameter | Type | Description |
|-----------|------|-------------|
| `product-id` | `uint` | ID of the product |
| `new-status` | `uint` | `1` = Active, `2` = Recalled, `3` = Archived |

Updates the lifecycle status of a product. Callable by the product's manufacturer or the contract owner.

---

### Ingredients

#### `add-ingredient`
| Parameter | Type | Description |
|-----------|------|-------------|
| `product-id` | `uint` | ID of the parent product |
| `inci-name` | `string-ascii 128` | INCI (International Nomenclature of Cosmetic Ingredients) name |
| `cas-number` | `string-ascii 32` | CAS registry number |
| `concentration` | `string-ascii 32` | Concentration as a string (e.g., `"2.5%"`) |
| `function` | `string-ascii 128` | Functional role (e.g., `"Emollient"`) |
| `safe` | `bool` | Whether the ingredient is currently flagged as safe |

Appends an ingredient to the product's ingredient ledger and returns the assigned slot index. Only the product's manufacturer may call this.

---

#### `update-ingredient-safety`
| Parameter | Type | Description |
|-----------|------|-------------|
| `product-id` | `uint` | ID of the parent product |
| `slot` | `uint` | Slot index of the ingredient to update |
| `safe` | `bool` | Updated safety flag |

Updates the safety flag on a previously registered ingredient slot. Only the product's manufacturer may call this.

---

### Clinical Trials

#### `register-trial`
| Parameter | Type | Description |
|-----------|------|-------------|
| `product-id` | `uint` | ID of the product under study |
| `title` | `string-ascii 256` | Study title |
| `protocol-hash` | `buff 32` | SHA-256 digest of the trial protocol document |
| `participants` | `uint` | Number of study participants (must be > 0) |
| `duration-days` | `uint` | Planned duration in days |

Registers a clinical trial in Pending status and returns its auto-assigned `trial-id`. Callable by registered manufacturers or auditors.

---

#### `start-trial`
| Parameter | Type | Description |
|-----------|------|-------------|
| `trial-id` | `uint` | ID of the trial to advance |

Moves a trial from Pending to Ongoing. Only the trial's sponsor may call this.

---

#### `complete-trial`
| Parameter | Type | Description |
|-----------|------|-------------|
| `trial-id` | `uint` | ID of the trial to complete |
| `results-hash` | `buff 32` | SHA-256 digest of the published results document |

Marks a trial as Completed and anchors the results hash on-chain. Only the trial's sponsor may call this, and the trial must currently be Ongoing.

---

#### `retract-trial`
| Parameter | Type | Description |
|-----------|------|-------------|
| `trial-id` | `uint` | ID of the trial to retract |

Sets a trial's status to Retracted. Callable by the trial's sponsor or the contract owner.

---

### Claims

#### `submit-claim`
| Parameter | Type | Description |
|-----------|------|-------------|
| `product-id` | `uint` | ID of the product the claim applies to |
| `trial-id` | `uint` | ID of a completed trial backing the claim |
| `description` | `string-ascii 512` | Human-readable claim statement |
| `evidence-uri` | `string-ascii 256` | URI pointing to supporting evidence (e.g., IPFS or HTTPS) |
| `evidence-hash` | `buff 32` | SHA-256 digest of the evidence document |

Submits a new marketing claim in Unverified status and returns its `claim-id`. The caller must be a registered manufacturer and the owner of the specified product. The backing trial must be in Completed status.

---

#### `vote-on-claim`
| Parameter | Type | Description |
|-----------|------|-------------|
| `claim-id` | `uint` | ID of the claim to vote on |
| `approved` | `bool` | `true` to approve, `false` to reject |
| `comment` | `string-ascii 256` | Auditor's written rationale |

Records a single vote from a registered auditor and updates the running tally. Each auditor may vote only once per claim.

---

#### `finalize-claim`
| Parameter | Type | Description |
|-----------|------|-------------|
| `claim-id` | `uint` | ID of the claim to finalize |

Resolves the claim's status based on the accumulated vote tally. If `approve-count > reject-count`, the claim becomes Verified; otherwise it becomes Disputed. At least one vote must exist. Callable by anyone.

---

### Read-Only

| Function | Parameters | Returns |
|----------|-----------|---------|
| `get-manufacturer` | `addr: principal` | Manufacturer record or `none` |
| `get-auditor` | `addr: principal` | Auditor record or `none` |
| `get-product` | `product-id: uint` | Product record or `none` |
| `get-ingredient` | `product-id: uint, slot: uint` | Ingredient record or `none` |
| `get-ingredient-count` | `product-id: uint` | `{ count: uint }` |
| `get-trial` | `trial-id: uint` | Trial record or `none` |
| `get-claim` | `claim-id: uint` | Claim record or `none` |
| `get-claim-vote` | `claim-id: uint, auditor: principal` | Vote record or `none` |
| `get-claim-tally` | `claim-id: uint` | `{ approve-count: uint, reject-count: uint }` or `none` |
| `verify-ingredient-hash` | `product-id: uint, provided-hash: buff 32` | `(ok true/false)` or error |
| `verify-formulation-hash` | `product-id: uint, provided-hash: buff 32` | `(ok true/false)` or error |
| `verify-trial-results-hash` | `trial-id: uint, provided-hash: buff 32` | `(ok true/false)` or error |
| `verify-claim-evidence-hash` | `claim-id: uint, provided-hash: buff 32` | `(ok true/false)` or error |
| `get-totals` | — | `(ok { products, trials, claims })` |

---

## Error Codes

| Code | Constant | Meaning |
|------|----------|---------|
| `u100` | `ERR-NOT-AUTHORIZED` | Caller lacks permission for this action |
| `u101` | `ERR-PRODUCT-NOT-FOUND` | No product exists with the given ID |
| `u102` | `ERR-PRODUCT-EXISTS` | Product already registered (reserved) |
| `u103` | `ERR-TRIAL-NOT-FOUND` | No trial exists with the given ID |
| `u104` | `ERR-TRIAL-EXISTS` | Trial already registered (reserved) |
| `u105` | `ERR-CLAIM-NOT-FOUND` | No claim exists with the given ID |
| `u106` | `ERR-INVALID-STATUS` | Status transition is not permitted |
| `u107` | `ERR-NOT-REGISTERED` | Address is not registered |
| `u108` | `ERR-ALREADY-REGISTERED` | Address is already registered |
| `u109` | `ERR-INVALID-PARAM` | A required parameter is missing or out of range |
| `u110` | `ERR-CLAIM-ALREADY-VOTED` | Auditor has already voted on this claim |

---

## Status Codes

### Product Status
| Value | Constant | Meaning |
|-------|----------|---------|
| `u1` | `STATUS-ACTIVE` | Product is commercially active |
| `u2` | `STATUS-RECALLED` | Product has been recalled |
| `u3` | `STATUS-ARCHIVED` | Product is discontinued and archived |

### Clinical Trial Status
| Value | Constant | Meaning |
|-------|----------|---------|
| `u1` | `TRIAL-PENDING` | Trial registered, not yet started |
| `u2` | `TRIAL-ONGOING` | Trial is actively running |
| `u3` | `TRIAL-COMPLETED` | Trial finished, results anchored |
| `u4` | `TRIAL-RETRACTED` | Trial has been retracted |

### Claim Verification Status
| Value | Constant | Meaning |
|-------|----------|---------|
| `u1` | `CLAIM-UNVERIFIED` | Claim submitted, awaiting votes |
| `u2` | `CLAIM-VERIFIED` | Approved by auditor majority |
| `u3` | `CLAIM-DISPUTED` | Rejected by auditor majority |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later

### Install Clarinet

```bash
brew install clarinet
```

Or using the installer script:

```bash
curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
sudo mv clarinet /usr/local/bin
```

### Clone and Set Up the Project

```bash
git clone https://github.com/your-org/beautyproof.git
cd beautyproof
clarinet check
```

`clarinet check` parses and type-checks all Clarity contracts. A clean output confirms the contract is valid.

---

## Running Tests

Place test files in the `tests/` directory using Clarinet's Deno-based test runner.

```bash
clarinet test
```

To run tests with a full code coverage report:

```bash
clarinet test --coverage
```

---

## Local Deployment with Clarinet Console

Start an interactive local devnet session:

```bash
clarinet console
```

Inside the console, deploy and interact with the contract directly. The deploying address becomes `CONTRACT-OWNER`.

Example session:

```clarity
;; Register a manufacturer
(contract-call? .beautyproof register-manufacturer
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  "Acme Cosmetics Ltd"
  "Germany")

;; Register a product (call as the manufacturer)
(contract-call? .beautyproof register-product
  "HydraGlow Serum"
  "BATCH-2026-001"
  0x<ingredient-sha256-hex>
  0x<formulation-sha256-hex>)
```

---

## Testnet Deployment

1. Configure your deployer wallet in `settings/Testnet.toml` with a funded Stacks testnet address.

2. Deploy using the Clarinet CLI:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

3. Confirm the deployment on the [Stacks Explorer](https://explorer.hiro.so/?chain=testnet) by searching for your deployer address.

---

## Mainnet Deployment

1. Ensure your deployer wallet in `settings/Mainnet.toml` holds sufficient STX to cover transaction fees.

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

4. Record the deployed contract principal. The `tx-sender` at deployment time becomes the permanent `CONTRACT-OWNER` and is the only address authorized to register manufacturers and auditors.

---

## Document Hashing

All off-chain documents (ingredient lists, formulation sheets, trial protocols, trial results, claim evidence) must be hashed with SHA-256 before submission. The 32-byte digest is stored on-chain and can be verified at any time using the corresponding `verify-*-hash` read-only functions.

Example using OpenSSL:

```bash
openssl dgst -sha256 -binary ingredient-list.pdf | xxd -p
```

Pass the resulting 32-byte hex value as a `buff 32` argument in your contract call.

---

## License

MIT