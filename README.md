# Spend Sorter

An Android app that records what you spend and receive, and sorts it into sections, so you can see where every rupee went. Built with Flutter and Kotlin.

**[Download the Android app (APK, 50 MB)](https://github.com/AayushPatel1110/SpendSorter/raw/download/SpendSorter.apk)**

## Features

### Recording payments
- Reads bank SMS as they arrive, and can import past SMS: recent months, everything, from a date, or a single day
- Search every payment by name, note, amount, account, date or anything else, and filter by section and date range
- Export payments to an Excel file, for any period
- Update from inside the app when a newer version is on GitHub
- Create your own labels with icons, and remove any label you do not use
- See your total balance drop as you spend
- Enter your monthly income to see spent, saved and expected savings
- Reads Google Pay and Paytm notifications (their wording is matched by estimate, so check the results)
- Optionally reads HDFC alert emails from Gmail
- Merges the same payment from SMS, email and app into one entry, with a badge for each source
- Separates money spent (debit) from money received (credit), for each bank account
- Add cash payments by hand, set an account balance or add funds

### Sorting
- A popup to pick a section as soon as you pay: Food, Cafe, Grocery, Drinks, Petrol or Other
- Salary, Friend, Refund or Other for money received
- Add a note; swipe the popup left or right to deal with it later
- Suggests the section you used last for a payee, but saves nothing until you tap
- Optionally applies one section to all waiting payments from the same payee

### Reminders
- A "Waiting for a section" list and a reminder notification
- A Live Update notification (the "island" on supported phones) with section buttons. It goes when the payment is sorted, another payment arrives, or after an hour

### Seeing where it went
- Today, Yesterday and All views, with the day's total up front
- A calendar with circles sized by each day's spending; tap a day for its analytics
- Analytics for a day, month, 3 months, 1 year or all time
- A date-wise sheet with debit and credit columns, which you can copy into Excel or Google Sheets
- Budgets for sections
- A count of payments collected from each source, with a check for likely duplicates

### Look
- Light, dark and system themes

## Install

1. On your Android phone, download the app: **[SpendSorter.apk](https://github.com/AayushPatel1110/SpendSorter/raw/download/SpendSorter.apk)**. You can also build it yourself (see [Build](#build)).
2. Open it on your phone and allow installing from that source.
3. Open the app and allow SMS, display over other apps, and notification access.
4. If Android greys out a permission, open **Settings > Apps > Spend Sorter > ⋮ > Allow restricted settings**.

For the island, open **⋮ > Island settings** and turn on live notifications if your phone offers it.

## Email setup (optional)

This works with **HDFC Bank** alert emails only. Turn on email alerts with HDFC first, and check that they arrive.

The app signs in to Gmail with an **app password**, a separate 16-letter password made for one app. Never enter your normal Google password.

### 1. Make an app password

1. On the Google account that receives the alerts, turn on **2-Step Verification**: <https://myaccount.google.com/security>
2. Open <https://myaccount.google.com/apppasswords>
3. Enter a name such as `Spend Sorter` and select **Create**.
4. Copy the 16-letter password. Google shows it only once.

If the app password page is not available, your account type or security settings do not allow it.

### 2. Connect the app

1. In Spend Sorter, open **⋮ > Gmail alerts**.
2. Enter the Gmail address and the app password.
3. Tap **Connect**.
4. Open **⋮ > Gmail alerts** again and tap **Check last 7 days**.

### 3. Get the popup when an email arrives

- Add that account to the Gmail app on your phone and keep its notifications on.
- Keep notification access on for Spend Sorter.

The app also checks recent mail each time you open it.

### Recommended: use a separate Gmail account

An app password gives access to the whole mailbox. To keep your main mailbox out of it, forward only the bank alerts to a new account.

1. Create a new Gmail account.
2. In your **main** Gmail on a computer, open **Settings > See all settings > Forwarding and POP/IMAP > Add a forwarding address**, and enter the new address.
3. Confirm with the code or link Google sends to the new account.
4. In your main Gmail, create a filter with **From:** `alerts@hdfcbank.bank.in`, and choose **Forward it to** the new address.
5. Follow steps 1 to 3 above with the **new** account.

Use the filter. A mail you forward by hand has your address as the sender, so the app skips it.

### Stop email access

Tap **⋮ > Gmail alerts > Disconnect**, and delete the app password at <https://myaccount.google.com/apppasswords>.

### What the app reads

It opens the inbox read-only and looks for mail whose sender contains `hdfcbank`. An email is recorded only if it has a transaction reference number. The app password is encrypted on the phone with a key from the Android Keystore.

## Privacy

The app asks to read SMS and notifications. Payments are stored on the phone. The app's code connects to the internet for two things: Gmail, only if you connect it, and GitHub, to check for and download updates. Nothing about your payments is sent to GitHub.

Read the code before you give any build these permissions.

## Build

You need Flutter, JDK 17 and the Android SDK.

```
flutter pub get
flutter build apk --release
```

The release build is signed with the debug key. Use your own signing key before you distribute it.

## Limits

- Android only.
- Written around HDFC Bank and Nagrik Sahkari Bank messages. Other banks' formats are untested.
- Email reading covers HDFC only.

## Contributors

- [AayushPatel1110](https://github.com/AayushPatel1110)
