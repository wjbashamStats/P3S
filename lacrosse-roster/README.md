# Roster Board (Google Sheets add-on)

A roster tool that runs inside the Google Sheet that collects your form responses. No outside hosting: the code is a Google Apps Script attached to the sheet, and every rating, note and team placement is saved in tabs of that same sheet.

## What it does

- **Applications**: reads every form response live from the sheet. You can filter by tournament, graduating class, position, team, tier and review status, and search by name, club, school or parent.
- **Viewed tracking**: opening a player marks them viewed and records who viewed them and when. Players nobody has opened yet have an orange dot.
- **Ranking**: a 1–5 star rating, a tier (Elite / Starter / Bubble / Not a fit, coloured purple / green / yellow like your roster tabs), a status (New, Reviewing, Invite, Accepted, Waitlist, Declined) and notes.
- **Tournaments read from the form**: each answer like `Sandstorm Lacrosse Festival - January 16-17 2027: Indio, CA(2031-2034)` gives a tournament name, dates, location and eligible graduating classes. Tournaments are listed in date order. A player who applied to a tournament outside their class gets a yellow chip and a warning, and you can filter for them with **Review status → Applied outside their class**. If a form option changes (e.g. Sandstorm went from 2030–2036 to 2031–2034), the newest response's version is used.
- **Team placement for each tournament**: a player can be on a different team at each tournament. Each team lists the graduating classes it takes, and the board suggests the matching team.
- **Rosters view**: pick a tournament to see the "Not placed" pool (best rated first) next to each team's roster, with a count by position. Move players with a dropdown, or copy a roster to paste anywhere.
- **Current players**: add them with the "Add current player" button, or paste rows into the **Current Players** tab. They're reviewed and placed the same way as applicants.
- **Export rosters to sheet**: writes a clean **Rosters** tab with one row per player per tournament. It includes sizes, jersey choices and parent contact info.

## Setup (about 5 minutes, once)

1. Open the Google Sheet that holds the form responses.
2. Go to **Extensions → Apps Script**.
3. In the editor, replace everything in `Code.gs` with the contents of [`Code.gs`](Code.gs).
4. Click **+ → Script**, name it `Import`, and paste in the contents of [`Import.gs`](Import.gs).
5. Click **+ → HTML**, name the file `Index` (exactly), and paste in the contents of [`Index.html`](Index.html).
6. Click **Save**, then go back to the sheet and reload the page.
7. A **Roster Board** menu appears. Choose **Roster Board → Set up / repair tabs**. Google asks you to authorize the script the first time; it only accesses this spreadsheet.
8. Choose **Roster Board → Import players from roster tabs** to load everyone from your existing roster tabs (see below).
9. Choose **Roster Board → Open roster board**.

The setup step adds these tabs. It never edits your form responses tab.

| Tab | Holds |
|---|---|
| Current Players | Your existing players: the form's columns, plus Height, Weight, Tier, Previous Tournaments and Import Notes |
| Import Review | Written by the roster import: merges, possible duplicates and skipped entries to check |
| Review | Viewed by, rating, tier, status, placements and notes for each player |
| Teams | Team names and the graduating classes each one takes |
| Tournaments | Tournaments that aren't on the form |
| Settings | Which tab holds the form responses (found automatically) |
| Rosters | Created when you click "Export rosters to sheet" |

If your responses tab isn't called "Form Responses 1", type its name next to **Responses tab** in the **Settings** tab.

## Importing players from your roster tabs

**Roster Board → Import players from roster tabs** reads your hand-built roster tabs, including the cell colours, and builds the **Current Players** list. Each player gets their name, class, position, club (where a tab has one), tier and every past tournament they played.

**Colours**

| Colour | Meaning |
|---|---|
| Purple | Elite |
| Green | Starter |
| Yellow | Bubble |
| Red | That team didn't attend, so these names are skipped |
| Orange | Kept, but with no tier; listed in Import Review |
| None | Counts as attended, with no tier |

A player's tier is the colour on the most recent tab they're coloured on. Tabs further left in the sheet count as more recent. A tier you pick in the board always wins over the imported one.

**How the tabs are read.** Each class block has a year header (`2031`, `2029/30`, `30/31 AA`). Within each block:
- **Roster column:** the column with the most (coloured) names.
- **Where the roster ends:** where the position column stops. "Chopping block", "Options", "Waitlist", "Unconfirmed", prospect columns and note columns are ignored.
- **Tables:** OC ROSTERS (Player / Grad Year / Position / Club) is read as a plain table.

**Which tabs.** The **Settings** tab lists them, one row each:
- **Past tournament tab:** counts toward "Previous Tournaments". Column C can give a display name, e.g. OC ROSTERS → OC Lax Classic, so one event counts once.
- **Future tournament tab:** column C is the tournament's name on the form (Sandstorm → Sandstorm Lacrosse Festival, The Arena → The Arena). Players on these tabs are placed on that tournament's team for their class block. Teams are created if missing.

Add or remove rows as tournaments happen. For example, once Sandstorm is played, change its row to **Past tournament tab**.

**Spelling differences** across tabs are merged when the names are one or two letters apart in the same class (Lionell/Lionel Pressley, Trevir/Trevor Gallup, Olllie/Ollie Byrne). A one-word entry ("Flynt") is attached when only one player in that class has that first name or surname.

**Import Review tab.** Every run writes:
- every merge, to check
- possible duplicates it did **not** merge (Chris / Christopher Schlein, Jax / Jackson Restrick); merge these by hand in Current Players
- players listed in different classes on different tabs
- orange names
- entries it skipped (Instagram handles, "Novelli friend Team ten", unmatched first names)

**Re-running is safe.** Players are matched by name, so nobody is duplicated. Tier, Previous Tournaments and Import Notes are refreshed each time. Class, position, club and hand are only filled in when blank, so your own corrections stay. Placements are only added for tournaments where the board doesn't already have one.

Height and weight are separate columns in Current Players and are left blank by the import.

## Sharing with your co-coach

Share the spreadsheet with them as an **Editor**. They get the same Roster Board menu, and their views and ratings are saved under their own email.

### Optional: a full-page link instead of the pop-up

In the Apps Script editor, go to **Deploy → New deployment → Web app** and choose:
- **Execute as:** User accessing the web app
- **Who has access:** Anyone with a Google account

Only people the spreadsheet is shared with can see any data. Everyone else gets an error. Bookmark the `/exec` link it gives you. After you change the code, use **Deploy → Manage deployments → Edit → New version** to update the link.

## Notes

- New form responses appear when you click **Refresh**.
- A player's review is linked to their response by submission timestamp + name. Don't edit those two cells in the responses tab, or the player shows up as unreviewed.
- If a family submits twice, the player appears twice. Review one and set the other's status to Declined, or delete the duplicate response row.
- Keep the tournament option format `Name - Month Day(s) Year: City, ST: (classes)` when you add new tournaments to the form, so dates and eligibility are picked up. Class lists can be `(2030-2032)`, `(2031, 2033, 2035)`, `(2034 Only)` or `2030-2034`. If an option has no year, the board picks the year that fits the season.
- Instagram and phone numbers are cleaned up for display and export; the sheet itself is never changed. Handles always show as `@handle`, whether the parent typed `@handle`, `handle`, or a full instagram.com link. Answers like "N/A" or "none" count as blank, and two handles in one answer ("Player: @a Parent: @b") both appear. US phone numbers show as `(410) 555-1234` whatever the format: tabs, dots, dashes, parentheses, `+1`, or no separators. Extensions and two numbers in one cell are kept. Anything that isn't a US number (e.g. international) is shown as typed.
- Headings are matched by keywords (e.g. "birth", "tournament", "jersey"), so small wording changes to the form are fine. Any extra question you add shows up at the bottom of the player's details.
