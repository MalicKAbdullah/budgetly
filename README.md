<div align="center">

<img src="assets/icon/icon.png" alt="Budgetly icon" width="96">

# Budgetly

A complete picture of your money: spending, budgets, accounts and what you share with friends, all in one place.

[![Latest release](https://img.shields.io/github/v/release/MalicKAbdullah/budgetly)](https://github.com/MalicKAbdullah/budgetly/releases/latest)
[![MIT licence](https://img.shields.io/github/license/MalicKAbdullah/budgetly)](LICENSE)
[Budgetly on the Offlyne store](https://offlyne-store.vercel.app/budgetly)

</div>

<table>
  <tr>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/1-dark.webp"><img src="docs/screenshots/1-light.webp" alt="The Budgetly home screen showing how much of December's budget is left, two budgets to watch and who owes money." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/2-dark.webp"><img src="docs/screenshots/2-light.webp" alt="The Budgets screen with December spending against each category's budget and what is left in each." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/3-dark.webp"><img src="docs/screenshots/3-light.webp" alt="The Activity list with December spending and income, and each day's transactions including a split bill." width="100%"></picture></td>
  </tr>
  <tr>
    <td align="center">What is left to spend</td>
    <td align="center">Monthly category budgets</td>
    <td align="center">Every transaction, searchable</td>
  </tr>
</table>

Budgetly is a free, open-source budget app for Android. Keep track of cash, bank accounts and money shared with friends, and see what is left to spend this month. It works in any currency and needs no account.

## Features

- **Accounts**: cash, bank, wallet and card, each with its own balance. A transfer between them does not count as spending.
- **Category budgets**: a monthly limit per category, with a warning when one is close to it or over it.
- **Split bills**: share an expense in either direction. Only your share counts as spending, and you can see who owes what and settle up.
- **Your currency**: choose any world currency. Amounts get its decimal places and follow your phone's number format.
- **Bank alerts**: if your currency is Pakistani rupees, turn bank and wallet notifications into entries that you confirm.
- **Savings target**: set an amount to keep and see what is free to spend above it.
- **Recurring entries**: salary, rent and subscriptions repeat weekly, monthly or yearly and catch up when you open the app.
- **Search and statements**: filter by date, category and account, and export a PDF statement of the dates you chose.
- **Home screen widgets**: what is left this month, and an overview of spending. Amounts can be masked.
- **App lock and backup**: a password or fingerprint lock, a recovery key, and encrypted backups to a folder you choose.

<table>
  <tr>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/4-dark.webp"><img src="docs/screenshots/4-light.webp" alt="The People screen listing who owes you and whom you owe after splitting bills." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/5-dark.webp"><img src="docs/screenshots/5-light.webp" alt="The first screen of Budgetly, asking which currency your amounts are in, with a button to use US dollars." width="100%"></picture></td>
    <td width="33%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/6-dark.webp"><img src="docs/screenshots/6-light.webp" alt="The Savings screen showing the amount free to spend above a target, with money lent out listed below." width="100%"></picture></td>
  </tr>
  <tr>
    <td align="center">Split bills, settle up</td>
    <td align="center">Choose your currency</td>
    <td align="center">Keep savings untouched</td>
  </tr>
</table>

## Install

1. On your phone, open the [latest release](https://github.com/MalicKAbdullah/budgetly/releases/latest).
2. Under Assets, download the file ending in `arm64-v8a.apk`. It fits most phones made since 2017. If Android says the app is not compatible, download the file ending in `universal.apk`.
3. Open the downloaded file. Android says your browser is not allowed to install unknown apps. Tap Settings, allow it, go back and tap Install.
4. Google Play Protect may warn about an app it has not seen or ask to scan it. The source for this app is in this repository if you want to check it first.
5. Open Budgetly, choose your currency, add an account such as Cash or your bank, then add your first transaction.
6. The app tells you when a new version is out. Tap the card to download it, then confirm the install. You can switch the check off in Settings.

## Privacy and permissions

Accounts, transactions, people, budgets and captured alerts stay on the phone in a file encrypted with AES-256-GCM. The key is kept in Android Keystore. A bank alert that arrives while Budgetly is closed waits in a second encrypted file until you next open it.

Some figures are readable outside those files. The widgets keep their totals and category names in the app's private storage, and Budgetly's own notifications show amounts. Android's cloud backup and phone-to-phone transfer are turned off for Budgetly, so use its encrypted backup to move your data.

Notification access lets Android show Budgetly every notification on the phone. Budgetly keeps only those that mention rupees and a payment word. With any other currency, its notification reader is switched off.

Network requests:

- If you choose a backup folder that a cloud app syncs, that app uploads the encrypted backup.
- The app asks `api.github.com` for the latest version when it opens. You can switch this off in Settings.
- It downloads an update from GitHub only when you tap to update.

There are no accounts, ads, analytics or crash reporting.

| Permission | Why | Optional |
| --- | --- | --- |
| Internet | Update check and download | Used only for those |
| Notification access | Read bank and wallet notifications, for Pakistani rupees only | Yes, you grant it in Android settings |
| Notifications | Budget warnings, monthly summary and captured alerts | Yes |
| Biometrics, fingerprint | Unlock the app | Yes |
| Install packages | Hand a downloaded update to Android's installer | Used only when you update |
| Network state, wake lock, foreground service, run at boot, vibrate | Added by the widget and notification libraries | No |

## Limits

- It holds one currency at a time and does not convert between currencies. Changing the currency keeps each number, and asks first if any would be rounded.
- Bank alert capture works only when your currency is Pakistani rupees. It reads amounts written as PKR or Rs, with wording such as sent to, received from, debited or credited. It is tuned to Meezan Bank messages, so check what it fills in.
- It does not connect to any bank, and it does not ask to read your SMS inbox.
- It does not import CSV files or data from other budget apps.
- Releases are for Android only. There is no sync between phones and no web version.
- If you forget the app lock password, you need the recovery key or fingerprint unlock to get back in.

## Questions

### Is Budgetly free?

Yes. It is free, open source under the MIT licence, and has no ads or paid tier.

### Does Budgetly work without internet or an account?

Yes. There is no account. Budgetly itself goes online only to check for and download updates, and you can switch the check off.

### Does Budgetly read my SMS messages?

It has no SMS permission. If you grant notification access, it can read the notification your messaging or bank app shows.

### Can I use dollars or euros?

Yes. Choose any world currency when you first open Budgetly, or later in Settings. Your amounts are not converted. Bank alert capture is only for Pakistani rupees.

### How do I move to a new phone?

Save an encrypted backup from Settings, copy the file over and choose Restore from backup.

## Build from source

You need Flutter 3.41.3 and the Android SDK.

```sh
git clone https://github.com/MalicKAbdullah/budgetly.git
cd budgetly
flutter pub get
flutter test
flutter build apk --release
```

Without `android/key.properties` the release build is signed with your debug key, so it cannot update an installed copy from GitHub.

[How it works](docs/how-it-works.md) describes the design.

## More from Offlyne

- [OpenLock](https://offlyne-store.vercel.app/openlock): Keeps your private apps private. Lock any app with a PIN or fingerprint, keep its notifications private and choose when it locks.
- [Tessera](https://offlyne-store.vercel.app/tessera): Beautiful widgets for your home screen, from clocks and weather to battery and calendar, styled the way you like.
- [Vaultly](https://offlyne-store.vercel.app/vaultly): One safe place for your passwords, passkeys, cards and two-factor codes, ready to fill in when you sign in.
- [Aithra](https://offlyne-store.vercel.app/aithra): A private AI assistant that lives on your phone. Talk to it, ask about your photos and documents, and let it help with everyday tasks.
- [Reflect](https://offlyne-store.vercel.app/reflect): A private journal for your thoughts, photos and moods over time.
- [Ledgerly](https://offlyne-store.vercel.app/ledgerly): Helps freelancers send invoices, follow payments and see what they earn.
- [DoseWise](https://offlyne-store.vercel.app/dosewise): Medication reminders for you and the people you care for.

## Licence

[MIT](LICENSE), copyright 2026 Abdullah Malik.
