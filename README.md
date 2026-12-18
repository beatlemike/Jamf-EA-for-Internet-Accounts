<img src="Internet%20Accounts%20EA%20Icon.png" alt="Internet Accounts EA" width="128">

# Jamf EA Internet Accounts
![platform][platform-Jamf-shield] ![language][language-zshell-shield]

**macOS** extension attribute for use in **Jamf** that reports the accounts shown in System Settings > Internet Accounts for each local user.

---

## Overview

| Extension Attribute | Per-User Report | Rolls Up Service Accounts | Filters Internal Apple Accounts | Needs Logged-In User |
|---------------------|-----------------|---------------------------|---------------------------------|----------------------|
| [Jamf EA Internet Accounts](Jamf%20EA%20Internet%20Accounts.zsh) | ✅ | ✅ | ✅ | ❌ |

---

## Table of Contents

- [What It Does](#what-it-does)
- [Where It Looks](#where-it-looks)
- [How It Works](#how-it-works)
- [Usage](#usage)
- [Notes for Developers](#notes-for-developers)

---

## What It Does

- Reads each local user's Accounts database
- Reports one account per line as `user: Type - username`
- Rolls Mail, Contacts and Calendar up under their parent account
- Hides internal Apple account types and federated Apple IDs (e.g. Apple School Manager logins)

---

## Where It Looks

**Accounts database:**
```
~/Library/Accounts/Accounts*.sqlite
```

**System-level paths:**
- `dscl . -list /Users UniqueID`
- `dscl . -read /Users/<user> NFSHomeDirectory`

---

## How It Works

1. **Find local users**
   - Lists users with a UID of 501 or higher and skips shared and system users

2. **Read the Accounts database**
   - Finds the user's `Accounts*.sqlite`, checks it isn't corrupt, and reads every account row

3. **Match System Settings**
   - Only account types on the allowlist are kept, and they are renamed to the names shown in Internet Accounts (iCloud, Google, Exchange, etc.)

4. **Roll up service accounts**
   - Mail, Mail (SMTP), Contacts and Calendar are hidden when their parent account (via `ZPARENTACCOUNT`) is a top-level account, or when they have no parent at all

5. **Return the result**
   - Duplicate lines are removed and the list is returned in `<result>` tags, or "No Internet Accounts found."

---

## Usage

Intended to be deployed as a Jamf extension attribute:

- Must be run as root
- Recurring inventory
- Requires no logged-in user

**Example output:**
```
jdoe: iCloud - jdoe@icloud.com
jdoe: iTunes Store - jdoe@icloud.com
```

---

## Notes for Developers

- iTunes Store is reported separately from iCloud because signing in to it is a separate login
- AppleIDAuthentication is intentionally excluded so federated Apple IDs don't show up
- The Accounts database can keep entries for accounts that were removed, so results can include accounts no longer signed in (`ZACTIVE` and `ZAUTHENTICATED` were tested and aren't fully reliable)
- Reading the database from a non-root context requires Full Disk Access

[platform-Jamf-shield]: https://img.shields.io/badge/platform-Jamf-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
