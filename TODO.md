# TODO

The one list of pending work. An item is added as soon as it is agreed or reported, and removed when it is built, its details then going to `docs/DESIGN.md` (the spec) or `docs/BUILD_NOTES.md` (what was checked). Longer design notes for an item live where the item points. What has not been seen or felt on a phone is in `docs/BUILD_NOTES.md` section 4.

## To refine with the owner

- **When the glow shows** (DESIGN.md 6.12, first version in 26.0.26). The owner wants to go on working on its rule. Known so far: the dailies must not all light up at once at 8 PM, which can still happen when many are on a streak of 3 or more; a streak's allowed gap counts; it is meant to suggest what is normally completed, not to show off streaks.
- **The weekly bars and the 12 months.** The owner gives feedback after seeing the first version (26.0.25). To judge: on the first day of a week with nothing logged, the new week's whole bar drops to a cool step even after a perfect week.

## Functional work

- **Guided new-task walk.** The engine exists. The questions, screens and way in are designed with the owner before any is built (DESIGN.md section 13 lists what to settle).
- **Saved filters and custom sorts on Track.** How they fit the filter button's gestures is the owner's call.
- **Widgets.** A today list, a single task, a heat map, a trend. The snapshot they read is written (DESIGN.md section 10). Still needed: an extension target with its own bundle ID and the App Group entitlement (made by hand in the developer portal, BUILD_NOTES.md section 3), the three files in `Solitus/Shared` added to it, and the widgets with their timelines.
- **Import of every task's history**, including from the owner's previous app. Waits for that app's export file.

## To look into

- A press that begins while cards are moving may go to the card arriving at that spot, not the one that was there. Seen once in a probe, unverified.

- As a completed card turns grey, its count slides right to make room for the check mark and lies over the word "Complete" for about 0.2 s (seen on the tracker card's recording, 2026-12-28).
- Cancelling the value sheet of a task with a target of two or more, left open since before the day changed, may show yesterday's fill for up to 2 s. Found by reading the code; nothing wrong is saved.

## Before the public release

- Remove the "Testing" group in Settings, and `SampleData` from release builds.
- Build the App Store page: screenshots, description, keywords, privacy details and the other listing material.

## Later

- The graphics version, a new major version: 3D glass and device motion, the light theme, more surface styles, fill effects and card shapes, warm and cold effects for streaks and neglect.
- A day view with Calendar events and Reminders, iPad extras, a finances area, and a tip jar after release (DESIGN.md section 13).
