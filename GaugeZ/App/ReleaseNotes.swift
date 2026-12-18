import Foundation

/// What one release changed, in the app's own words. Shipped in the binary rather than fetched
/// from the appcast: it has to be there on a first launch with no network, and it belongs to
/// the build it describes.
struct ReleaseNote: Equatable {
    /// Must equal `CFBundleShortVersionString` exactly; the regression checks fail a version
    /// bump that has no note.
    let version: String
    let headline: String
    let changes: [Change]

    struct Change: Equatable {
        let title: String
        let detail: String

        init(_ title: String, _ detail: String = "") {
            self.title = title
            self.detail = detail
        }
    }
}

enum ReleaseNotes {
    static let all: [ReleaseNote] = [
        ReleaseNote(
            version: "1.0.18",
            headline: "Cursor reads again, and DeepSeek joins the rail.",
            changes: [
                .init("Cursor, signed in",
                      "Newer Cursor builds lock their sign-in. GaugeZ now opens it. Press Refresh on Cursor's card and allow Keychain access once."),
                .init("A DeepSeek ring",
                      "Paste an API key in Settings → Providers. The ring empties as you spend and refills when you top up."),
                .init("A steadier Gaugedock",
                      "Tools show their real names, the timer keeps running through a skill, and longer command descriptions read properly."),
                .init("Easier to read over white",
                      "Match the Dock stays dark over a bright window.")
            ]
        ),
        ReleaseNote(
            version: "1.0.17",
            headline: "Talk to Claude from beside the Dock.",
            changes: [
                .init("Meet Gaugedock",
                      "A pill by the Dock for your Claude Code terminal sessions. See what Claude is doing, send it a message, and stop a turn. Switch it on in Settings → Gaugedock."),
                .init("Answer without switching windows",
                      "Claude's questions and permission prompts show up in the pill. Slash commands, the latest exchange, and pasted images too."),
                .init("Kiro stops costing credits",
                      "Checking your Kiro usage could spend real credits on newer versions. Not anymore."),
                .init("Fresher readings",
                      "OpenCode finds its new key, Kimi shows monthly limits, and MiniMax China accepts more keys.")
            ]
        ),
        ReleaseNote(
            version: "1.0.16",
            headline: "Only the sessions you can see.",
            changes: [
                .init("Sessions you actually have open",
                      "A Claude session paused with ctrl-Z, or one a background tool runs with no terminal, no longer shows up or chimes."),
                .init("Antigravity without the IDE",
                      "GaugeZ reads your Antigravity quota even when the app is closed, and tidies up after itself when you quit.")
            ]
        ),
        ReleaseNote(
            version: "1.0.15",
            headline: "Carry the rail round the corners.",
            changes: [
                .init("Drag it anywhere",
                      "Hold the handle and the rail follows along any edge and flows round the corners, then settles where you let go."),
                .init("A notch that comes alive",
                      "On a MacBook, small rings sit beside the camera, and the rail drips out of the notch like a drop of glass."),
                .init("Updates ask on the rail",
                      "A new version shows up with Update and Later. Put it off and a red dot keeps it in reach."),
                .init("Readings in the menu bar",
                      "Pick accounts and the menu bar shows what's left and when it resets."),
                .init("Small things",
                      "Rename any account, a shorter settings card, and an optional color ramp for the rings.")
            ]
        ),
        ReleaseNote(
            version: "1.0.14",
            headline: "Know if you're burning too fast.",
            changes: [
                .init("Over pace, or under it",
                      "Every window now says whether you're spending faster than time is passing. Claude can lead with a daily budget: a seventh of the week, per day."),
                .init("Seven more rings",
                      "Kimi, Command Code, Devin, Kiro, Ollama, MiniMax, and the Gemini API. Switch them on in Settings → Providers."),
                .init("Alerts at your levels",
                      "Pick the warning and critical points yourself in Settings → Notifications."),
                .init("Codex knows when it's done",
                      "Finished turns chime and peek like Claude's. The card adds Spark and code-review limits and a 30-day chart."),
                .init("A rail that gets out of the way",
                      "It hides over full-screen apps, and you can drag it to any edge."),
                .init("Small things",
                      "Ghostty tab focus, usage right in the menu bar menu, your own alert sounds, and a peek that lasts as long as you like.")
            ]
        ),
        ReleaseNote(
            version: "1.0.13",
            headline: "Limits tell you when they bite, and when they let go.",
            changes: [
                .init("A card when a limit is reached",
                      "The rail opens and names the window. Dismiss it, or let it fold away."),
                .init("A card when a limit resets",
                      "Quota is back? The rail says so, before you notice on your own."),
                .init("Sounds for limits",
                      "Optional chimes for limits reached, limits reset, and the 20% alerts, in the new Settings → Notifications. Hear each one before you pick it."),
                .init("Notifications can switch off",
                      "One switch for the 20% and 0% notifications, beside the per-provider bells."),
                .init("Click a session, land on its tab",
                      "In Terminal, iTerm2, and cmux the session's own tab comes forward. Elsewhere, the app does.")
            ]
        ),
        ReleaseNote(
            version: "1.0.12",
            headline: "No more Keychain nagging, and room for a second Codex account.",
            changes: [
                .init("Keychain stops asking",
                      "Background refreshes never show the password dialogue. Only Retry can."),
                .init("Signed out by an update? No blank ring",
                      "If Claude Code clears your login, the last reading stays, dimmed."),
                .init("Antigravity stops jumping",
                      "The ring reads the same whichever source answered, and an empty limit no longer hides a healthy one."),
                .init("See your unused Codex resets",
                      "The detail card shows how many you have and when the next one expires."),
                .init("More than one Codex account",
                      "Each extra Codex home gets its own ring, like extra Claude profiles.")
            ]
        ),
        ReleaseNote(
            version: "1.0.11",
            headline: "Liquid Glass, for real.",
            changes: [
                .init("The rail is made of the system's Liquid Glass",
                      "On macOS 26 the rail, its cards, the gear, and the folded pill use the real material: the desktop refracts through them and the rim catches the light. Older Macs keep the frosted look."),
                .init("Cards and their pointer are one piece",
                      "The detail card's pointer is part of the same glass, with no seam where they meet."),
                .init("Buttons that look like buttons",
                      "The card buttons are glass, at full strength, the same size in every card, and a bright arc sweeps their rim under the pointer. Long provider names no longer get squeezed."),
                .init("Show and Edge are glass segmented controls",
                      "Full width, matching the buttons, with a selection that slides."),
                .init("The rail's top curve matches its bottom",
                      "The shoulder now rolls off the screen edge the way the foot does."),
                .init("Resizing the rail",
                      "The resize mark in the middle of the rail's inner edge shows the resize cursor and works on the top and bottom edges too.")
            ]
        ),
        ReleaseNote(
            version: "1.0.10",
            headline: "Every message in your language.",
            changes: [
                .init("Provider messages are translated",
                      "Sign-in problems, unreachable services, and rate-limit notices from every provider now appear in the language you chose."),
                .init("So are the quota windows",
                      "5-hour limit, weekly limits, premium requests, and the other window names read naturally in all 21 languages."),
                .init("Settings tooltips too",
                      "The source description for each provider and the Keychain messages follow the app language.")
            ]
        ),
        ReleaseNote(
            version: "1.0.9",
            headline: "GaugeZ speaks your language.",
            changes: [
                .init("21 languages besides English",
                      "Arabic, Bengali, Bosnian, Chinese (Simplified and Hong Kong), Filipino, French, German, Hindi, Italian, Japanese, Korean, Marathi, Portuguese (Brazil), Russian, Spanish, Tamil, Telugu, Turkish, Urdu, and Vietnamese."),
                .init("Pick one in Settings → General",
                      "The Language menu applies at once, no restart. System (Default) follows macOS."),
                .init("Claude sessions no longer get stuck",
                      "Desktop-app sessions are found again, and a local slash command such as /cost no longer shows as Working."),
                .init("Token renewal for the default Claude Code sign-in",
                      "Renewal now works for the default profile and waits out rate-limit backoff before launching the CLI.")
            ]
        ),
        ReleaseNote(
            version: "1.0.8",
            headline: "Settings, sorted.",
            changes: [
                .init("A General page",
                      "Launch at login, app presence, and session options have their own page. Appearance now covers only the rail."),
                .init("A leaner quick settings card",
                      "The rail's card keeps providers, visibility, edge, and color. Everything set once lives in Preferences."),
                .init("Pick your session sounds",
                      "Choose a sound for finished work and another for needs input, and preview each before it fires."),
                .init("Diagnostics as a list",
                      "Providers are rows instead of uneven cards, and usage alerts sit inside each provider row.")
            ]
        ),
        ReleaseNote(
            version: "1.0.7",
            headline: "The notch is yours to size.",
            changes: [
                .init("Resize the notch by dragging its inner edge",
                      "Grab the strip along the notch's inner edge and pull. It snaps to the default size with a tap, and a double-click resets it."),
                .init("Or set it in Settings",
                      "A Notch Size slider in Settings → Appearance and in the rail's own settings card, from 70% to 140%."),
                .init("Everything scales together",
                      "Rings, labels, the settings button, and how many rings fit a page all follow the size, on every edge.")
            ]
        ),
        ReleaseNote(
            version: "1.0.6",
            headline: "GitHub Copilot joins the rail, limits can tell you before they bite, and sessions say when they finish.",
            changes: [
                .init("GitHub Copilot is a new ring",
                      "Reads GitHub's Copilot quota endpoint with GH_TOKEN or the GitHub CLI sign-in. Premium requests headline it. Enable it in Settings."),
                .init("Usage alerts at 20% and 0% remaining",
                      "A system notification once per crossing, never repeated while a limit stays crossed. Mute any provider from its row in Settings → Providers."),
                .init("The rail peeks when a session finishes or needs you",
                      "With session activity on, the rail opens for five seconds and shows which session it was. Click it to raise the owning app. Optional sounds tell finished from waiting; they start off."),
                .init("Cursor without the editor, and team plans",
                      "A cursor-agent login gets a ring on its own, and enterprise and team accounts read their included usage and shared on-demand budget instead of reporting nothing."),
                .init("Antigravity when it is closed",
                      "Google's quota endpoint is asked with the saved sign-in, and when it will not answer for the account, the card shows a clearly labeled count of today's model turns instead of a guessed percentage."),
                .init("Sub-1% readings stop rounding to 0% or 100%",
                      "Fractions survive from the endpoint to the ring. Below 1% left shows a tenth, or <0.1%, and only a real zero turns the ring red."),
                .init("Rails on every display",
                      "Choose All displays in Settings → Appearance to get a rail on each connected screen."),
                .init("Refresh one provider from the menu bar",
                      "Refresh Provider lists each enabled ring."),
                .init("Erase all data and quit",
                      "Diagnostics can remove GaugeZ's settings, cached readings, and login registration so a reinstall starts clean. Provider sign-ins stay with their own apps.")
            ]
        ),
        ReleaseNote(
            version: "1.0.5",
            headline: "OpenCode joins the rail, sessions tell you how long, and a few things stop going wrong.",
            changes: [
                .init("OpenCode Go is a new ring",
                      "Reads the Go plan's official usage endpoint with the key OpenCode stores on sign-in. Enable it in Settings."),
                .init("Codex and Antigravity show activity",
                      "Inferred from recent writes to their local logs, and labeled as inferred. Every session row now says how long it has been in its state."),
                .init("A card that fits the screen",
                      "Long session lists are capped to what the display can hold, with \"and N more\" for the rest."),
                .init("Dock, menu bar, or neither",
                      "Choose where GaugeZ shows itself in Settings → Appearance. Relaunching from Applications always brings Settings back."),
                .init("The rail joins a MacBook's notch",
                      "On the top edge of a display with a notch, the rail centers under it and hides at rest; reaching the notch opens it."),
                .init("Waking from sleep no longer blanks Claude",
                      "A Keychain that cannot answer yet right after wake was mistaken for a refusal, which erased the reading until you retried."),
                .init("Codex without the desktop app",
                      "A codex CLI on your PATH is found, and without one the CLI's ChatGPT sign-in is used to read the same usage endpoint."),
                .init("Grok Build sessions stop reading as working forever",
                      "A session counts as working only while its log was written in the last 45 seconds."),
                .init("Distant resets show a date",
                      "A monthly window resetting in four weeks said \"Mon\", which read as this Monday.")
            ]
        ),
        ReleaseNote(
            version: "1.0.4",
            headline: "GLM, Grok Build, multiple Claude Code accounts, and rail paging.",
            changes: [
                .init("GLM ring for the Z.ai Coding Plan", "Using a key already held by Claude Code, ZCode, or OpenCode."),
                .init("Grok Build ring", "The xAI account allowance, on-demand spend, and latest session cost."),
                .init("Multiple Claude Code accounts", "~/.claude-* profiles get their own rings, sessions, and settings."),
                .init("Rail paging", "When enabled accounts no longer fit the screen, a page control in the drag handle cycles through them."),
                .init("Session activity covers Cursor and Grok Build", "Alongside Claude Code."),
                .init("Fewer Keychain prompts", "Claude Code credentials are cached in memory and re-read only when the item changes or you retry."),
                .init("Updates announced in the menu bar", "An update found while GaugeZ is in the background no longer shows an alert you might not see.")
            ]
        ),
        ReleaseNote(
            version: "1.0.3",
            headline: "Any edge, any window, and honest retries.",
            changes: [
                .init("Top and bottom edges", "The rail sits on any of the four screen edges."),
                .init("Pick the rail's window", "Choose which quota window or model the ring reports."),
                .init("Claude Code session activity", "Opt in to see working, waiting, and idle sessions from local metadata."),
                .init("Retry backoff that survives relaunch", "Rate-limit penalties persist and honor server deadlines up to 15 minutes.")
            ]
        ),
        ReleaseNote(
            version: "1.0.2",
            headline: "Move the rail where you want it.",
            changes: [
                .init("Drag the rail along the screen edge", "With a snap to center."),
                .init("Polished drag handle and settings button")
            ]
        ),
        ReleaseNote(
            version: "1.0.1",
            headline: "A new face.",
            changes: [
                .init("New wordmark font")
            ]
        ),
        ReleaseNote(
            version: "1.0.0",
            headline: "The first release.",
            changes: [
                .init("Claude, Codex, Cursor, and Antigravity", "Each read from the tool already signed in on this Mac."),
                .init("An edge rail, not a window", "A slim tab that expands on hover and never steals focus."),
                .init("Automatic updates", "Signed and verified with Sparkle.")
            ]
        )
    ]

    static func note(for version: String) -> ReleaseNote? {
        all.first { $0.version == version }
    }

    /// The note worth showing on this launch, if any. `notes` is a parameter so the rule can be
    /// checked against a fixed history.
    static func unseen(in version: String, lastSeen: String?, notes: [ReleaseNote] = all) -> ReleaseNote? {
        guard lastSeen != version else { return nil }
        return notes.first { $0.version == version }
    }
}
