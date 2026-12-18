# Local ledger

## Direction

The app is meant to be fully usable with no Sure server: a basic finance app
for people whose money lives in Apple Card, Apple Cash and other accounts
Wallet shares. Connecting to a Sure server stays the paid path, and someone who
starts without a server must be able to move to one later.

That needs a place on the device to keep financial records. The local ledger is
that place. It belongs to the device, not to a Sure session.

The [receipt inbox](Architecture.md#receipt-inbox) stores local documents separately.
A receipt link changes only its filing status. It never writes to the Wallet ledger.

## What exists

The ledger stores Wallet transactions. An on-device account's transaction list
reads from it instead of asking Wallet on every visit.

- `LocalLedger` (`App/Domain/LocalLedger`) is the storage seam.
  `SwiftDataLocalLedger` implements it with SwiftData, which adds no dependency
  and runs on every deployment target.
- `WalletLedgerSourcing` reads Wallet in increments.
  `FinanceKitWalletLedgerSource` keeps one FinanceKit history token per account,
  so an account shared later starts from its full history.
  It orders changes by UUID and copies each record into the result once.
- `WalletLedgerImporter` copies changes into the ledger. It runs one pass at a
  time: two passes from the same checkpoint could let an older snapshot
  overwrite a newer one.
- `LocalLedgerTransactionHistoryClient` imports, then lists the account's
  activity. The screen, its 31-day window and its filters are unchanged.

## Rules

- **Changes and checkpoint are saved together.** The checkpoint row lives in the
  same store as the transactions and is written in the same save. A checkpoint
  saved without its changes would skip them for good.
- **Transactions are matched by Wallet's identifier.** Reading the same change
  twice updates a row instead of adding one, so a full re-read is always safe.
- **Nothing is deleted by absence.** A transaction leaves the ledger only when
  Wallet reports it deleted. An account that stops being shared, or a narrower
  permission, removes nothing.
- **Amounts are integer minor units with a currency code**, held as a magnitude
  plus a credit flag, exactly as Wallet reports them. No sign is normalized in
  storage.
- **Logout does not touch it.** The file is at
  `Application Support/am.sure.local-ledger/Ledger.store`, outside the
  `am.sure.insights` directory that logout erases. Subscription loss and server
  changes leave it alone as well.
- **It never leaves the device by itself.** CloudKit mirroring is off. The file
  keeps the platform's default protection (readable after first unlock) so a
  background import can write to it later. It is included in device backups,
  because it will hold records that exist nowhere else.
- **Schema changes are explicit.** Stored properties live in
  `LocalLedgerSchemaV1`. Changing one needs a new versioned schema and a stage
  in `LocalLedgerMigrationPlan`.

## When Wallet cannot be read

If an import fails and the ledger has been filled before, the stored history is
shown with the existing "Downloaded transactions" banner. If it has never been
filled, the failure is shown. If the ledger file cannot be opened at launch, the
transaction list reads Wallet directly, as it did before the ledger existed.
That fallback has to go once the ledger holds records Wallet does not have.

## Known limits

- **Not verified on a device.** The Simulator has no Wallet data, so
  `FinanceKitWalletLedgerSource` is compiled but has only been exercised through
  the `WalletLedgerSourcing` seam with fakes.
- **A full re-read cannot report deletions.** When Wallet discards a history
  token, everything is read again, and transactions deleted in the gap stay in
  the ledger.
- **Spending comparison and the account list still read Wallet directly.**
- **The background delivery extension does not write to the ledger.** It has no
  access to the app's own container; that needs the shared app group.

## Not built yet

1. Accounts and balances in the ledger, so they outlive a Wallet permission
   change, and spending comparison reading from it.
2. Records the user owns: categories, notes, and transactions and accounts
   entered by hand. This replaces the read-only rule for on-device data and
   needs a product decision on what Wallet access revocation hides.
3. Moving to a Sure server. Wallet data is replayed from Wallet through the
   FinanceKit publisher, so nothing is copied out of the ledger. Records the
   user owns are then sent through Sure's transaction API.
