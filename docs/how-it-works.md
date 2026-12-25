# How Budgetly works

Budgetly is a Flutter app (Riverpod for state, go_router for navigation). Encryption, storage, backup, app lock and updates come from [secure-suite-core](https://github.com/MalicKAbdullah/secure-suite-core).

## Storage

The whole dataset is serialized to JSON, encrypted with AES-256-GCM under a random key held in the platform keystore, and written as one file on every change. Amounts are integers in the minor units of the one currency the dataset is in. Account balances are derived from the opening balance and the transactions, never stored. Android backup and device transfer are turned off for the app.

## Currency

The owner chooses an ISO 4217 currency on first launch. Data written without one is in Pakistani rupees. Changing the currency relabels amounts and converts nothing. Where the new currency has fewer decimal places, amounts are rounded half away from zero and listed for the owner before the change.

## Money rules

- A transfer moves money between your own accounts and is neither spending nor income.
- A split records each person's share. Spending and budgets count only your own share.
- A settlement moves cash in or out of an account, clears that person's oldest debt first, and is neither spending nor income.
- The savings target is one number. Free to spend is the total across accounts, plus any money lent out that you mark as still yours, minus the target.
- A category can be marked as adding to or taking from savings. Money marked this way is left out of spending and income.

## Bank alert capture

`CaptureListener` is an Android `NotificationListenerService`, enabled only while the currency is PKR. It keeps a notification when its text contains `PKR` or `Rs ` and one of `sent to`, `received from`, `debited` or `credited`. Texts wait in a file sealed with an AES-256-GCM Keystore key that needs no unlock, because alerts arrive while the phone and the app are locked. When Budgetly opens, they move into the encrypted dataset, which keeps the newest 200, and leave the queue only once saved. The parser (`sms_parser.dart`) reads amount, direction, counterparty and date, and is tuned to Meezan Bank message shapes. Nothing becomes a transaction until you confirm it.

## Backups

A `.budgetlybackup` file holds the data encrypted with AES-256-GCM under a key derived with Argon2id from a backup passphrase, so it restores on any phone. Automatic backup writes to a folder chosen through Android's folder picker. Restore replaces all data.

## Widgets

Two widgets read a small snapshot of totals and category names from app preferences. No transaction, note or person name is written there. Turning amounts off masks the figures.

## Store build

`flutter build apk --release --dart-define=OFFLYNE_STORE=fdroid` removes the update check, for stores that deliver updates themselves.

See also [unlock performance](PERFORMANCE.md).
