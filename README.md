# 🔒 Focus Mode

A tiny Mac app that blocks distracting apps (like Firefox and Discord) while you study.

- Pick the apps to block and how long to focus (15, 25, 45 or 60 minutes, or your own time)
- Click **Start Focusing**. If you open a blocked app, Focus Mode closes it right away.
- When the time's up, you get a 🎉

## Download

1. Download **Focus Mode.zip** from the [latest release](../../releases/latest) and double-click it.
2. Drag **Focus Mode** into your **Applications** folder.
3. The first time you open it, macOS will warn you because it isn't from the App Store. Click **Done**, then go to **System Settings → Privacy & Security** and click **Open Anyway**.

Needs macOS 14 (Sonoma) or newer.

## Build it yourself

You need Xcode or the Command Line Tools installed (`xcode-select --install`).

```bash
./source/build.sh
```

This creates `Focus Mode.app` in the main folder.

## What's inside

| File | What it does |
| --- | --- |
| `source/FocusMode.swift` | The whole app: the screens and the blocking |
| `source/MakeIcon.swift` | Draws the purple lock icon |
| `source/build.sh` | Builds everything into `Focus Mode.app` |
