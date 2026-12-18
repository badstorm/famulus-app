# Famulus app

The owner's control room for their [Famulus](https://github.com/duckpage/famulus) agents: what came in, what the agent did, what waits for a decision. Desktop first (Linux, macOS, Windows); mobile comes later from the same code.

The design is in [issue #1](https://github.com/duckpage/famulus-app/issues/1). The look follows [the Famulus brand](https://github.com/duckpage/duckpage-brand/tree/main/brands/famulus).

## What it does

- **Famuli.** Each famulus is one Famulus agent, known by its name (the `identity.name` it signs with). The app connects to several. The menu in the top bar shows the name of the one in view and picks another; the whole app shows that one. Next to the menu, a count of the decisions waiting in the other famuli.
- **Home.** To decide (approvals and questions, answered in place), the runs in progress, the recent runs, and the agent's state on one line.
- **A run's page.** What came in, what the agent did, the updates it sent for it, the files it wrote, who decided, and a follow-up.
- **Activity.** Every run, filtered by origin; the search asks the agent's core beyond the runs already loaded.
- **Workspaces, Files, Skills.** Folders and downloads; skills are read, edited, created and deleted from the app.
- **Logs, Cloud consults.** The agent's log and the questions it sent to the cloud model, allowed or refused.
- **Notifications.** Updates from the agent and its modules, live and in a list, with an unread count; a notification tied to a run opens it. In the background they also become system notifications, where a click opens the run (or the list).
- **Settings.** This app's language and theme; the connected famuli; each famulus's modules and actions, its config file one section at a time (from the schemas the agent declares, restart included), its device tokens, and its owner password.

Adding a famulus asks for its address and the owner's password. The password is used once, to get a device token (`POST /api/v1/auth/token`), and the token is kept in the OS secure store: Keychain, Credential Manager or libsecret. The agent's instance key identifies a famulus, so the same famulus cannot be added twice.

## Build and run

You need Flutter (stable). On Linux, the secure store also needs libsecret:

```sh
sudo apt install libsecret-1-dev
```

Then:

```sh
flutter pub get        # also generates the translations
flutter run -d linux   # or macos, windows
```

## Tests

```sh
flutter analyze
flutter test
```

`test/live_test.dart` talks to a real agent, and runs only when it is told where one is. It gets a token, reads the status, runs, requests, workspaces and skills, opens the live events, and revokes the token at the end.

```sh
FAMULUS_URL=http://127.0.0.1:3000 FAMULUS_PASSWORD_FILE=path/to/owner-password flutter test test/live_test.dart
```

## Languages

English and Italian, with Flutter's `gen-l10n`: `lib/l10n/app_en.arb` is the template, `app_it.arb` the Italian. The app follows the system language unless one is picked in Settings. What the agent writes is shown as it is, never translated.

To add a string, add it to both files; `flutter pub get` (or any build) generates the code.

## Layout of the code

| Path | What it holds |
|---|---|
| `lib/api/` | The client API: models, the HTTP client, the live events (SSE). |
| `lib/state/` | The app's state: the connected agents, their sessions, settings, storage. |
| `lib/brand/` | The brand's colours as a dark (ink) and light (paper) theme. |
| `lib/ui/` | The window and its pages. |
| `lib/l10n/` | The translations. |
