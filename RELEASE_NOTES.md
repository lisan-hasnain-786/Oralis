A voice-first assistant for email and calendar, built for blind and visually impaired users.

> **Gmail only for now.** Outlook, iCloud, Yahoo and other accounts are not supported yet.

### What's new

- **API keys are hidden in Settings.** Your Anthropic and ElevenLabs keys now show as dots, so nobody can read them if you share your screen. A line under each one tells you that a key is saved.

If you have 4.1 or anything older, please update. Those versions do not have the mail password and meeting link fixes from 4.2.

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
