# Pick a day

Pick a day lets a user choose a month-day; PhotoSwipe then loads every library photo whose creation date matches that month and day in any year.

## Sub-features

- `day-open` opens the calendar sheet from the On This Day header or from End of Queue.
- `day-load` Load replaces the queue with photos for the selected month-day.
- `day-empty` a day with no matches shows End of Queue empty copy.
- `day-completed` completed month-days show a red decoration on the calendar.

## How to get to it (user POV)

- Tap the On This Day header / calendar button (`Pick a day, currently <Month D>`).
- From End of Queue, tap Pick another day.

## Driving it with the simulator harness

Preconditions:

- Photos access granted.
- Seeded photos dated today. Optionally keep a second pair dated a different month-day if you need a non-empty other day.

- **Open picker.** Tap `Pick a day, currently`. The sheet title is Pick a Day. Screenshot `day-picker`.
- **Load today.** Select today’s date if it is not selected, tap Load. `current-photo-card` appears and the header subtitle is today’s month-day title.
- **Empty day.** Pick a month-day you have not seeded (for example 1 February if today is not that date and the library has no matches). Tap Load. `end-of-queue` exists and the copy says there are no library photos from that day. Screenshot `day-empty`.
- **Return.** Pick today again so later features have a deck.
- **Proof.** The empty-day screenshot plus a screenshot of the deck after loading today. Feature id `pick-day`.

## Gotchas

- Matching is month and day only, every year. A photo from 2019-12-08 counts on December 8.
- `simctl addmedia` uses the file’s metadata/mtime. The prepare script stamps seed PNGs to now so they match today.
- The calendar is a `UICalendarView`. Drive it with visible date labels, not SwiftUI identifiers.
- Completed days persist in the app’s Application Support `completed-days.json` on that simulator. A leftover red dot is not a load failure.
