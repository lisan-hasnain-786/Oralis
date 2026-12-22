A voice-first assistant for email and calendar, built for blind and visually impaired users.

> **Gmail only for now.** Outlook, iCloud, Yahoo and other accounts are not supported yet.

### Security update: please replace 4.1 and earlier

- **Mail passwords are always encrypted.** Oralis now refuses the unencrypted mail port 143, and uses an encrypted connection on every other port.
- **Fake meeting links are ignored.** An invite with an address that only looks like Zoom, Google Meet, Teams or Webex is no longer treated as a meeting link.

### Install (free, no security warning)

Open Terminal and run:

```
curl -fsSL https://raw.githubusercontent.com/lisan-hasnain-786/Oralis/main/install.sh | bash
```

Or download the DMG below and drag Oralis to Applications. The first time you open it, macOS blocks it because it is not notarized by Apple. Go to System Settings, Privacy & Security, and choose Open Anyway. The "READ ME FIRST" file in the DMG has the steps.

Then open **Settings** and paste **your own Anthropic API key** to turn on the AI. This build contains no keys.

### Requirements

- macOS 14 or later, Apple silicon or Intel
- A Gmail account
- Your own Anthropic API key
