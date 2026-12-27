A voice-first assistant for email and calendar, built for blind and visually impaired users.

> **Gmail only for now.** Outlook, iCloud, Yahoo and other accounts are not supported yet.

### What's new

- **Reading an answer again:** with VoiceOver on, the conversation is now a text you can go back to. Tab to it, then use the arrow keys to read it by line, word or character. Before, VoiceOver could not reach earlier answers.
- **Keyboard:** Tab reaches every control, including the voice menus, switches and sliders in Settings.
- **Permissions:** Oralis asks for the microphone when you first talk to it, not when it opens.

Oralis 4.4 fixed these bugs:

- **Greeting:** Oralis no longer calls everyone Hasnain. To be greeted by name, type yours in **Settings > Voice**.
- **Replies:** they go to the other person, also when the last email in the conversation was yours, and stay in the same conversation. Forwarding includes the original email, but not its attachments.
- **Reading:** Oralis reads the newest email you received, and handles older character sets.
- **Calendar:** when Oralis can't understand a date it asks you, and no longer guesses.
- **Accounts:** removing one also removes its saved login and mail from your Mac. Mail from two accounts no longer mixes.
- **Keyboard and VoiceOver:** Option+Space works from any app without the Accessibility permission. Tab reaches the buttons. Command+A and Command+Delete work in text fields again, and deleting or archiving selected emails asks first.

New in 4.3: your Anthropic and ElevenLabs keys show as dots in Settings, so nobody can read them if you share your screen.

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
