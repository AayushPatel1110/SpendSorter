# Spend Sorter

An Android app that records what you spend and receive, and sorts it into sections such as Food, Cafe, Grocery, Drinks and Petrol. Built with Flutter and Kotlin.

## Features

- Reads bank SMS, payment app notifications and, optionally, HDFC alert emails
- A popup to choose a section as soon as you pay
- Today, Yesterday and All views, analytics, a calendar and a date-wise sheet
- Reminders for payments that have no section yet
- Light, dark and system themes

## Privacy

The app asks to read SMS and notifications. Payments are stored on the phone. The only network connection is to Gmail, and only if you connect it with an app password, which is stored encrypted on the phone.

Read the code before you give any build these permissions.

## Build

You need Flutter, JDK 17 and the Android SDK.

```
flutter pub get
flutter build apk --release
```

The release build is signed with the debug key. Use your own signing key before you distribute it.

## Limits

- Written around HDFC Bank and Nagrik Sahkari Bank messages. Other banks' formats are untested.
- Android only.
