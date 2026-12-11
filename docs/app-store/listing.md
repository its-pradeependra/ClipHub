# ClipHub — App Store Connect listing

Copy each field into App Store Connect → Apps → ClipHub. Character limits are Apple's.

## App information

| Field | Value |
|---|---|
| Name (30) | ClipHub: Copy & Paste (plain "ClipHub" is taken on the store) |
| Subtitle (30) | Clipboard History & Paste |
| Bundle ID | com.kayease.ClipHub |
| Company name | Kayease Global Solutions LLP |
| SKU | CLIPHUB-MAC-001 |
| Primary category | Productivity |
| Secondary category | Utilities |
| Content rights | Does not contain third-party content |
| Age rating | Answer "None" to every question → 4+ |
| Price | Your choice (Free or a paid tier) |

## Version 1.0 (build 1)

**Promotional text (170)**

Never lose what you copied. ClipHub keeps a searchable history of your clipboard in the menu bar — private, local and one shortcut away.

**Description (4000)**

ClipHub is a fast, private clipboard manager that lives in your menu bar.

Everything you copy — text, links, images, files and screenshots — is saved to a searchable history. Press a keyboard shortcut, type a few letters, and paste any earlier item straight into the app you're working in.

FAST
• Open your history from anywhere with a customizable shortcut
• Type to search instantly, with fuzzy matching and regular expressions
• Paste the selected item directly into the frontmost app
• Paste without formatting when you only want plain text

ORGANIZED
• Pin the items you use most and give them their own shortcuts
• Keep the history as long or as short as you like
• Choose which content types to save
• Capture screenshots saved as files, alongside everything else you copy

PRIVATE
• Your history stays on your Mac — ClipHub makes no network connections
• Ignore specific apps, such as password managers
• Pause capture any time, or ignore just the next copy
• Optionally clear the history when you quit

AT HOME ON YOUR MAC
• Lives quietly in the menu bar
• Launch at login
• Shortcuts actions for automating your clipboard
• Available in more than 40 languages

ClipHub uses macOS Accessibility permission only to paste the item you choose into the app you're using. It never reads your screen or your keystrokes.

**Keywords (100)**

clipboard,history,paste,copy,manager,menu bar,snippets,pin,search,productivity,screenshot

**Support URL:** https://kayease.com/products/cliphub  (support email: team@kayease.com)

**Marketing URL (optional):** https://kayease.com/products/cliphub

**Copyright:** 2026 KAYEASE GLOBAL SOLUTIONS LLP

## App Privacy (the questionnaire)

- "Do you or your third-party partners collect data from this app?" → **No, we do not collect data from this app.**
- Result shown on the store: **Data Not Collected**.
- Privacy Policy URL: https://kayease.com/products/cliphub/privacy-policy
- License Agreement: leave Apple's Standard EULA. ClipHub's own terms (https://kayease.com/products/cliphub/terms) add to it.

This is accurate: the app has no network entitlement and no networking code, and its
history is stored only in the app's sandbox container on the user's Mac.

## Export compliance

Already answered in the build (`ITSAppUsesNonExemptEncryption = NO`), so App Store Connect
won't ask.

## App Review information → Notes

Paste this into "Notes" (no sign-in is needed, so leave "Sign-in required" unchecked):

```
ClipHub is a menu-bar clipboard manager. It has no Dock icon; look for the clipboard
icon in the menu bar after launch.

How to test:
1. Launch ClipHub, then press Shift-Command-C (or click the menu bar icon).
2. The first time, the popup explains why ClipHub needs Accessibility access and
   offers a button that opens System Settings > Privacy & Security > Accessibility.
   Turn ClipHub on there. (Or choose "Continue without auto-paste": the history
   still works and clicking an item copies it, to be pasted with Command-V.)
3. Copy a few pieces of text in any app (e.g. TextEdit).
4. Press Shift-Command-C again, type to search, and click an item (or press Return)
   to paste it into TextEdit.

Why Accessibility permission is requested:
ClipHub uses it for one purpose: after the user picks an item, it posts a
Command-V key event so the item is pasted into the app the user was working in.
It does not read screen contents, other apps' UI, or keystrokes.

Optional screenshot capture: in Settings the user can choose a screenshot folder
(via an open panel). ClipHub then adds new screenshots from that folder to the history.
It only reads the folder the user picked (security-scoped bookmark).

The app makes no network connections and collects no data.
```

**Contact information:** your name, a phone number, and team@kayease.com.
