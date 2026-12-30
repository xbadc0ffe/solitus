# TODO

The one list of pending work. An item is added as soon as it is agreed or reported, and removed when it is built, its details then going to `docs/DESIGN.md` (the spec) or `docs/BUILD_NOTES.md` (what was checked). Longer design notes for an item live where the item points. What has not been seen or felt on a phone is in `docs/BUILD_NOTES.md` section 4.

## To refine with the owner

- **A quieter glow** (DESIGN.md 7.2, 9.1). Agreed 2026-12-30: tone the evening glow's look down a bit, "more subtle but still noticable". The numbers are `SLWarningLevels`.
- **When the glow shows** (DESIGN.md 6.12, first version in 26.0.26). The owner wants to go on working on its rule. Known so far: the dailies must not all light up at once at 8 PM, which can still happen when many are on a streak of 3 or more; a streak's allowed gap counts; it is meant to suggest what is normally completed, not to show off streaks.

## Functional work

- **Small header buttons on Tasks** (DESIGN.md 7.7). Agreed 2026-12-30: Categories and Add become small buttons with only the tag and the +, no text.
- **Guided new-task walk.** Next up. The + opens a choice: a larger Guided option and a smaller Manual one. The engine exists; the owner has given a first page order, and the pages and words are designed with the owner before they are built (DESIGN.md section 13).
- **Saved filters and custom sorts on Track.** How they fit the filter button's gestures is the owner's call.
- **Widgets.** A today list, a single task, a heat map, a trend. The snapshot they read is written (DESIGN.md section 10). Still needed: an extension target with its own bundle ID and the App Group entitlement (made by hand in the developer portal, BUILD_NOTES.md section 3), the three files in `Solitus/Shared` added to it, and the widgets with their timelines.

## Before the public release

- Remove the "Testing" group in Settings, and `SampleData` from release builds.
- Build the App Store page: screenshots, description, keywords, privacy details and the other listing material.

## Later

- The graphics version, a new major version: 3D glass and device motion, the light theme, more surface styles, fill effects and card shapes, warm and cold effects for streaks and neglect.
- A day view with Calendar events and Reminders, iPad extras, a finances area, and a tip jar after release (DESIGN.md section 13).
