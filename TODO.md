# TODO

The one list of pending work. An item is added as soon as it is agreed or reported, and removed when it is built, its details then going to `docs/DESIGN.md` (the spec) or `docs/BUILD_NOTES.md` (what was checked). Longer design notes for an item live where the item points. What has not been seen or felt on a phone is in `docs/BUILD_NOTES.md` section 4.

## Being built

- **Completion of a hold** (owner, 2026-12-27). The fill stays full when the hold lands instead of filling a second time; a short shine crosses the card, with a subtle haptic to match.
- **Calendars that suit the period** (owner, 2026-12-27). A weekly task's calendar shows each week as one full bar in the week's heat; a monthly task's opens on a 12-month calendar, and choosing a month opens its days.
- **A glow before a task is missed** (owner, 2026-12-27). First version: a daily task on an active streak and not yet done, from 8 PM; a weekly or monthly one on an active streak while it is expiring (DESIGN.md 6.11). A light amber or white glow, noticeable but not begging for attention.

## To refine with the owner

- **When the glow shows.** The owner wants to go on working on its rule. Known so far: the dailies must not all light up at once at 8 PM; a streak's allowed gap counts; it is meant to suggest what is normally completed, not to show off streaks.
- **The weekly bars.** The owner gives feedback after seeing the first version.

## Functional work

- **Guided new-task walk.** The engine exists. The questions, screens and way in are designed with the owner before any is built (DESIGN.md section 13 lists what to settle).
- **Saved filters and custom sorts on Track.** How they fit the filter button's gestures is the owner's call.
- **Widgets.** A today list, a single task, a heat map, a trend. The snapshot they read is written (DESIGN.md section 10). Still needed: an extension target with its own bundle ID and the App Group entitlement (made by hand in the developer portal, BUILD_NOTES.md section 3), the three files in `Solitus/Shared` added to it, and the widgets with their timelines.
- **Import of every task's history**, including from the owner's previous app. Waits for that app's export file.

## To look into

- A press that begins while cards are moving may go to the card arriving at that spot, not the one that was there. Seen once in a probe, unverified.

## Before the public release

- Remove the "Testing" group in Settings, and `SampleData` from release builds.
- Build the App Store page: screenshots, description, keywords, privacy details and the other listing material.

## Later

- The graphics version, a new major version: 3D glass and device motion, the light theme, more surface styles, fill effects and card shapes, warm and cold effects for streaks and neglect.
- A day view with Calendar events and Reminders, iPad extras, a finances area, and a tip jar after release (DESIGN.md section 13).
