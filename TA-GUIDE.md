# The Website: A TA's Guide

*This is the website portion of the simulation TA bible. It assumes you
are new to the course, comfortable with basic R, not much of a
programmer otherwise, and that you have an AI assistant to lean on. It
walks through what the website is, what you must do each semester to
keep it alive, how to make the changes that predictably come up, and
what to do when something breaks. The course-materials portion (Canvas,
assignments, grading) lives elsewhere.*

*Two other documents matter: [README.md](README.md) is the quick
reference for the repository itself (what each folder is, filename
conventions, one-line fixes), and [intake/README.md](intake/README.md)
holds the step-by-step **runbooks** for the big once-a-semester
operations. This guide tells the story and points you to those at the
right moments.*

---

## 0. Read this first

**Your job, in one sentence:** keep a website running that students
never edit directly — everything they do flows through Google Forms,
and robots rebuild the site from that data automatically.

Five facts protect you from every disaster:

1. **You can't destroy history.** The site's code lives in git, which
   keeps every prior version of every file. If you break something,
   the old version is always recoverable. The live site also keeps
   serving its last good build until a *successful* new build replaces
   it — a broken build never takes the site down; it just stops
   updates until fixed.
2. **The robot goes to sleep.** GitHub silently disables the site's
   automatic rebuilds after ~60 days without repository activity —
   which is exactly what a winter or summer break looks like. Waking
   it up is one click (§4, launch day). If "the site stopped
   updating," check this first, always.
3. **The password that expires.** The Google side asks GitHub to
   rebuild the site using a stored token that has an expiration date.
   A new one must be minted every year (§4, launch day). If form
   submissions stop triggering rebuilds mid-year, this is suspect #2.
4. **Never publish the intake tabs.** The workbook tabs holding form
   responses contain student emails. They must never be shared
   publicly or "published to the web." The vote tabs are the one
   designed exception (they hold no emails). Everything the site needs
   is served through code that strips identity first.
5. **Ask your AI assistant properly.** When you're stuck, paste in the
   *exact* error message plus the *contents of the relevant file* (or
   a link — this repository is public at
   `github.com/capeucmerced/ucmlegsim`). "The website is broken" gets
   you nothing; "this GitHub Actions log ends with this error, and
   here is the file it mentions" gets you an answer.

---

## 1. What the website actually is

**The site** — [ucmlegsim.com](https://ucmlegsim.com) — is a
[Quarto](https://quarto.org) website. Each page is a plain-text file
ending in `.qmd` (Quarto markdown): mostly ordinary text, with chunks
of R code that run *when the site is built* to produce the tables,
maps, and charts. Building ("rendering") turns those `.qmd` files into
the finished HTML. Nobody ever edits HTML by hand.

**The code** lives in a GitHub repository:
`github.com/capeucmerced/ucmlegsim`. GitHub is where the code is
stored, versioned, and built. `capeucmerced` is a GitHub account the
department controls (note for later: it is a regular *user* account,
not an "organization" — this matters once, in §4).

**The building and hosting** are both GitHub's:

- **GitHub Actions** is GitHub's build robot. The recipe file is
  `.github/workflows/update-site.yml`; the workflow's name in the
  interface is **Build and Deploy Site**. It rebuilds the whole site
  (1) on every push of new code, (2) hourly as a backstop, (3) when
  you press its "Run workflow" button, and (4) whenever the Google
  side asks it to — which is how a form submission updates the site
  within ~10 minutes.
- **GitHub Pages** serves the built site to the world at
  ucmlegsim.com.

**The data** lives on the Google side, all owned by one department
Google account (the "CAPE sim account" — you'll be handed its login,
§2). Each year gets its own Drive folder, `LegSim <year>`, containing:

- **LegSim Intake** — THE workbook. Every Google Form files its
  responses into one tab of this spreadsheet, alongside two
  hand-maintained tabs: **Roster** (who is who: each student's email,
  role, and persona/org/outlet) and **Budgets**. When you fix
  something by hand, it's almost always here.
- **LegSim Votes** — the vote-entry workbook used live in class.
- **LegSim Files** — every PDF students file (bills, letters,
  agendas, profiles), auto-named and auto-sorted.
- The Google Forms themselves, and two template Docs.

**The automation** is Apps Script — JavaScript code attached to the
intake workbook (in the Sheet: Extensions → Apps Script). It numbers
bills, assembles bill PDFs from a template, files uploads under
canonical names, keeps form dropdowns in sync, and asks GitHub for a
rebuild after each submission. Every Apps Script file is mirrored in
this repository under `intake/apps-script/` — **the repo copies are
the master**. If code needs changing, change it here first, then paste
it into the Apps Script editor.

**The bridge between Google and the site** is the *gateway*: one Apps
Script "web app" (`newsfeed_api.gs`) with a public URL ending in
`/exec`. It serves the workbook's data as JSON **with all emails and
student names stripped**. When the site builds, it fetches from the
gateway. The gateway URL is written in exactly two places:
`INTAKE_API_URL` in `scripts/shared.R` and `FEED_URL` in `js/feed.js`.

**The one live wire:** almost everything on the site updates by
rebuild (~10 minutes). The Wire — the journalist newsfeed — is the
exception: the reader's *browser* fetches posts straight from the
gateway, so posts appear in seconds with no rebuild at all.

Putting it together:

```
student signs into a Google Form and submits
        │
        ▼
row lands in a tab of the LegSim Intake workbook
        │
        ▼
Apps Script reacts: numbers the bill / files the PDF / etc.,
then calls GitHub: "rebuild the site"
        │
        ▼
GitHub Actions renders every page (fetching de-identified
data from the gateway) and deploys to ucmlegsim.com
        │
        ▼
the change is live, usually within ~10 minutes

(Wire posts skip the bottom half: browsers read them
 straight from the gateway, seconds after posting.)
```

**The privacy model** (memorize this part):

- Student **emails** exist only inside the intake workbook and reach
  the site never. The gateway strips them; intake tabs are never
  shared or published.
- Student **names** don't appear on the site either. Senators appear
  as their assigned real-senator *persona*; lobbyists as their
  *organization*; journalists as their *outlet* (their Roster name
  cells are deliberately left blank, which makes Wire bylines show
  the paper's name alone).
- The **archive** (`archive/` — prior years' complete sites) is
  frozen. Never edit anything in it.

---

## 2. Getting your access (do this in week one)

Five things, in order. Each is quick; waiting on other people is the
slow part, so start early.

1. **Make yourself a GitHub account** (skip if you have one). Go to
   [github.com](https://github.com), Sign up, use an email you'll
   still own after graduating. Free tier is fine.

2. **Get write access to the repository.** Ask the CAPE director (or
   the outgoing TA) to add your GitHub username as a **collaborator**
   on `capeucmerced/ucmlegsim`. Whoever can sign in as `capeucmerced`
   does this at: repository → Settings → Collaborators → Add people.
   You'll get an email invitation — accept it. "Write" access lets
   you edit code and watch builds; it's all you need.

3. **Get the CAPE sim Google account login** from the CAPE director.
   This is the department Google account that owns the whole Google
   side. Treat its password like a grade roster. You will do all
   Google-side admin work signed in as this account.

   > **The one Google gotcha you'll hit immediately:** if your
   > personal Gmail and the CAPE account are signed into the same
   > browser, opening Extensions → Apps Script often fails with
   > "Sorry, unable to open the file." Google opened the editor under
   > the wrong account. Fix forever: do CAPE-account work in an
   > **incognito/private window** signed into only the CAPE account
   > (or a separate browser profile dedicated to it).

4. **Find the year's Drive folder.** Signed in as the CAPE account,
   open Drive and find `LegSim <year>`. Open the LegSim Intake
   workbook and bookmark it — you'll live there.

5. **Optional, not urgent: a local copy of the code.** For routine
   semester operations you do **not** need R, Quarto, or anything
   installed — small code edits can be made directly on the GitHub
   website (§6), and all building happens in the cloud. Set up a
   local copy only when you get to §7.

---

## 3. The rhythm of a semester

The website work clusters into four moments. Each has a detailed
runbook in [intake/README.md](intake/README.md); this section tells
you when to use which and what actually happens.

| When | What | Runbook section |
| --- | --- | --- |
| Before the semester | Stand up this year's Google side; archive last year | "Yearly turnover", "Deploy checklist" |
| First week | Wake the robot, mint the token, the launch push | "Launch day" |
| When the class list is final | Fill the Roster, provision bill docs, sync dropdowns | "Roster day" |
| All semester | Watch, fix data by hand, add stragglers | §5 of this guide |
| After finals | Freeze the year into the archive | "Yearly turnover" again |

A few translations of what those runbooks accomplish:

**Yearly turnover** exists so no year ever overwrites another. Google
side: a brand-new `LegSim <year>` folder gets fresh copies of the
workbooks and forms (the old folder just sits there forever as the
raw-data archive). Website side: the retiring year's finished site is
crawled into `archive/<year>/` (see `scripts/archive_site.ps1` and the
notes at the bottom of README.md), and the new year starts with
emptied intake data. The repo's yearly bindings — gateway URL, form
links, vote-sheet URLs — all live in **one file**, `scripts/shared.R`,
plus the feed URL in `js/feed.js`.

**Launch day** is three unforgiving details and one push:
the auto-disabled workflow must be re-enabled *first* (a disabled
workflow ignores everything, including your push); the `GITHUB_TOKEN`
script property gets a fresh token (details in §4 below — the runbook
has the exact clicks); and the token test only works *after* the new
code is on `main`. Do it in the runbook's order and it just works.

**Roster day** is where students become senators. The iron rule: a
senator row's First/Last/District/Party must match
`files/csvs/senator_list.csv` **letter for letter** — that name is the
join key connecting bills, votes, and pages. Lobbyist and journalist
rows get their Org Code / Outlet and **blank name cells** (that's the
anonymity working, not an oversight). Then two functions run in the
Apps Script editor: `provisionBillDocs()` (creates and shares each
senator's two draft docs; rerun until it says nothing left to do — it
safely skips anyone already provisioned) and `syncRosterDropdowns()`
(fills every form dropdown from the real roster). Students confirm
their own hookup with the **Check My Role** form (in the site's Filing
Cabinet): it emails them what the system thinks they are.

---

## 4. The GitHub token, fully explained (because it *will* bite)

Every form submission ends with Apps Script calling GitHub's API:
"rebuild the site." GitHub only obeys if the call carries a valid
**personal access token (PAT)** — a long password-like string — stored
in the Apps Script project as the Script Property `GITHUB_TOKEN`
(Apps Script editor → Project Settings ⚙ → Script Properties).

What you need to know:

- **Type matters.** It must be a **classic** token with the single
  scope **`public_repo`**. GitHub's newer "fine-grained" tokens
  *cannot work here*: `capeucmerced` is a plain user account, not an
  organization, and fine-grained tokens can only target your own
  account or an organization you belong to. If you follow a generic
  tutorial and it 403s, this is why.
- **Where to mint it:** signed in as an account with write access to
  the repo, go to GitHub → Settings → Developer settings → Personal
  access tokens → **Tokens (classic)** → Generate new token. Name it,
  set the expiration past the semester, tick `public_repo` only,
  generate, copy immediately (it's shown once), paste into the
  `GITHUB_TOKEN` Script Property.
- **Whose account?** Minting it while signed in *as `capeucmerced`*
  is best — then it never depends on any individual keeping repo
  access. A token from your personal account works identically but
  dies if your access is ever removed.
- **It expires.** When it does (or when the account loses access),
  the symptom is: submissions still land in the workbook, but the
  site stops updating until the hourly build (and the Apps Script
  execution log shows the rebuild call failing with 401/403). Fix:
  mint a fresh token, update the property. Takes five minutes.
- **Script Properties survive code re-pastes.** Updating `.gs` code
  never wipes the token (or any other stored setting).

---

## 5. Running the simulation (your semester-long duties)

Honestly, the system mostly runs itself. Your recurring work:

**Watch the builds (weekly, 30 seconds).** Repository → Actions. Green
checks: fine. A yellow dot (queued) behind a running build is normal —
a build is never interrupted, and submissions that arrive while it
runs collapse into one queued build that picks them all up. An
occasional grey octagon (cancelled) is also normal: it is a queued
build that a newer one replaced, and the newer one contains everything.
A **red X** means a build failed and the site is frozen at its last
good state — see §8.

**Hook up new registrations.** Students who register late append
themselves to the Roster tab (email + name, nothing else). You fill in
their Role and role fields — senator persona *exactly* as in
`senator_list.csv`, or Org Code, or Outlet (name cells blank for
those two) — then rerun `provisionBillDocs()`, `syncRosterDropdowns()`,
and `refileProfiles()`. That last one matters: a student who uploads a
role profile *before* their row is hooked up gets it silently dropped
(you receive a "handler error on Profiles" email at the time);
`refileProfiles()` files every such upload once the rows exist. They
verify with Check My Role.

**Fix data by hand.** The design principle: *the workbook is the
database and you are allowed to edit it.* A bad Wire post, a wrong
contribution amount, a duplicate letter — edit or delete the row in
the matching intake tab. Wire changes show in seconds; everything else
on the next build. Two cautions: (1) never delete rows in the
**Bills** tab to undo a bill — bill numbering reads the highest SB
number present, and "When bills are filed wrong" below has the right
procedure for every case; (2) votes are fixed in the **LegSim Votes**
workbook, not the intake workbook.

### When bills are filed wrong

Every one of these happened in the first two days of bill filing in
2026. How a filing works, which explains all of them: the form collects
the title, digest, and flags; the **legal text is copied from the
student's Draft A or Draft B doc at the moment they click Submit**; the
bill gets the next SB number; the student is emailed the finished PDF;
the site shows it after the next build.

| What you see | What happened | Fix |
| --- | --- | --- |
| Legal text is only the draft doc's "How to write your bill" instructions | They submitted before writing in the provisioned doc (or wrote in a copy, their own doc, Suggesting mode, or a second tab) | Student puts the text in the right draft and files an **Amendment**, all "Updated" fields blank |
| The instructions print above or below real bill text | They never deleted the instruction block | Student deletes it, files an Amendment |
| The whole bill prints in blue | The draft docs start in italics; italic means "added language" | Student turns italics off for everything except language added to existing law, files an Amendment |
| One senator has three or four bills | Told to amend, they chose "New bill" again | Keep the good copies, **void** the others (below) |
| Subject is a paragraph, or ends in ".." | The short subject is a title of a few words | Amendment with only "Updated short subject" filled |
| A bill is missing from the site and two senators' rows show the same SB number | Filed within seconds of each other; both took the same number and the site shows only the later row (a numbering lock added Oct 2026 should prevent this) | Run `repairDuplicateBillNumbers()` — the buried bill is re-filed under the next free number, no resubmission |
| Student says they filed; no bill | Wrong Google account (not their registered one). The row is marked `void: not a registered senator account` and the sender is emailed why. (Before Dec 2026 this was silent: those rows have a blank SB Number and a blank Status, and `listUnnumberedBills()` lists them.) | Refile from the registered account: the form shows the account it is recording at its top, with a Switch account link. Check My Role confirms which account is registered |

To tell whether a student wrote their text before or after submitting:
open the draft doc (its ID is in their Roster row's Bill Doc cells) and
use File → Version history. The Bills tab has the submission time.

**Hiding a botched earlier version.** An amendment keeps the previous
PDF and the bill page lists it under Previous Text. To remove it, trash
`LASTNAME_SBn_v1.pdf` in LegSim Files → `previous_bills`, then LegSim →
Rebuild site now. Do **not** use the Status column for this: voiding
the original row of a bill you are keeping blanks its title, digest,
and flags, because amendment rows only hold what changed.

**Voiding a whole bill** (a duplicate, or one filed by mistake):

1. Bills tab: type `void` in the Status cell of **every** row with that
   SB Number. The number is retired for good; gaps are harmless.
2. LegSim Files → `bills`: trash `LASTNAME_SBn.pdf`.
3. Apps Script editor: run `syncBillDropdowns`. It rebuilds the two form
   pickers (the Bills form's "Which of your bills does this amend?" and
   the Letters form's bill picker) and the vote sheets' Bill dropdown
   from the bills now on file, so the voided bill drops out of all three
   and every title is current.
4. LegSim → Rebuild site now.

Check the Letters and Referrals tabs first — anything already filed
against that bill would point at nothing.

**What to tell students before bills are due** (send this; most of the
table above disappears):

1. Write your legal text in your Draft A / Draft B doc **first**, and
   delete the instructions in it. Only those two shared docs work, one
   bill per doc.
2. Only language you are *adding to existing law* is italic; struck
   text is what you remove. Everything else is plain. Don't color.
3. Then fill in the form from your registered Google account. The
   subject is a short title, no period.
4. An email arrives in a minute or two. "Filed", with your PDF: read
   it. "Not filed": it says why, usually the wrong Google account (the
   form shows the account at its top). No email at all: ask me.
5. To fix anything after submitting, choose **Amendment**. Never choose
   "New bill" a second time for the same bill.

Make sure the course's bill assignment instructions say the same thing.
In 2026 they still described the old process, where students wrote a
whole bill themselves, and students followed them.

**Replace files.** A corrected bill PDF, letter, agenda, or profile
can be dropped over the old one — same folder, same exact filename —
either in `files/pdfs/...` (commit + push) or by re-submitting through
the form. Filename conventions are in README.md.

**Agendas, all at once.** If the agenda template changes (it must
never carry a time or room — the script strips such lines anyway) or a
committee's membership was corrected after agendas were filed, open the
Apps Script editor and run `rebuildAgendas`. It regenerates every filed
agenda from its sheet row with the current template and membership,
keeps each meeting's revision trail, emails nobody, and asks the site to
rebuild. `previewAgendaTemplate` / `fixAgendaTemplate` tidy the template
itself.

**During class votes:** nothing. The vote sheet's own script stamps
dates; the site reads the published vote tabs on each build.

**How the vote tabs' senator columns behave.** Each assignments
submission re-syncs them, with one rule: a column that holds votes is
history and is never rewritten, moved onto other data, or deleted. A tab
with no votes yet is laid out fresh in district order. On a tab with
votes, a new member gets a new column after the current members; a
member who leaves keeps their column and its votes, greyed out and
parked at the far right (the name stays in the header so the site still
counts those votes); an empty, unneeded column is deleted. After editing
the Assignments tab by hand, run `resyncVoteSheets` in the intake
project's Apps Script editor — its log says what changed on each tab. If a
student gets a "request access" screen on the vote workbook, its link
sharing has slipped back to Restricted: run `openVoteWorkbookToEveryone`
in the intake project's Apps Script editor (or `openToEveryone` in the
workbook's own), which sets Anyone with the link → Editor.

---

## 6. Making the predictable changes

First, the universal mechanic. Every site change is: edit a file in
the repository → commit (save with a message) → push (send to GitHub)
→ Actions rebuilds automatically. For a single file, the GitHub
website alone suffices:

> **Editing without installing anything:** on github.com, open the
> file → click the pencil icon → make the change → "Commit changes"
> (green button). That commit *is* the push; the rebuild starts
> immediately. This is fine for text edits, CSV rows, and small
> fixes.

Now the changes that predictably come up:

**Page wording.** Top-level pages are the `.qmd` files at the repo
root (`index.qmd`, `bills.qmd`, `help.qmd`, `life-of-a-bill.qmd`, …).
Text in them is ordinary markdown — edit and commit. Leave the R code
chunks alone unless you know why you're in one.

**New senators after an election.** `files/csvs/senator_list.csv` is
the canon: District, First Name, Last Name, Party (plus
Leadership/Committee columns filled during the sim). Update the rows
that changed. Remember the iron rule — the Roster's senator rows must
match this file exactly, so if a persona changes mid-cycle, change it
in both places. District boundaries themselves basically never change;
the map data (`files/other/`) stays put.

**Add/remove/rename a lobbyist organization.**
`files/csvs/lobbyist_list.csv`: one row per org — display name, its
short **Code** (the uppercase key used in filenames and the Roster),
Spending Power (leave blank until you've set the year's tiers; blank =
no badge on the tile), and its brand Color (hex) for the tile and
bill-page bookmarks. Adding a row creates the tile and its page on the
next build. Also give the org a row in the workbook's Budgets tab.

**Add/remove a newspaper.** `files/csvs/journalist_list.csv`: Newspaper
(display name), Link (optional; the outlet's own articles page if the
class makes one). Each row automatically gets a tile on News and its
own page (wire history + profile). The profile-PDF filename is derived
from the name (lowercased, punctuation → underscores), so renaming an
outlet mid-semester orphans an uploaded profile — avoid renames after
profiles start arriving.

**Change the bill policy-topic list.** The topic dropdowns live in the
Bills form itself. Edit the form's question choices directly in the
Google Forms editor (signed in as the CAPE account). Keep site-side
displays in mind: topics are just text, nothing else keys off them.

**Campaign finance numbers.** Three things set the money game, and the
same numbers live in two places that must match: `scripts/shared.R` (the
site's displays) and `intake/apps-script/finance.gs` (the rules enforced
when a lobbyist files a contribution). (1) Each org's tier is the
Spending Power column of `lobbyist_list.csv` (High/Medium/Low — this also
puts the badge on its tile), and each tier's PAC budget is
`TIER_BUDGETS`. (2) The per-senator limit is `CONTRIBUTION_LIMIT`. (3)
Each senator's goal is the Goal column of `senator_list.csv`, with a Race
label shown beside it (2026 used "Not up in 2026" = $50k, "Safe" = $90k,
"Close race" = $150k). Change a number in both files, then in the Apps
Script editor run `setupBudgets()` (rewrites the Budgets ledger) and
`patchSpendingForm()` (re-states the rules on the form). A contribution
that breaks a rule is refused whole and the lobbyist is emailed why;
refused rows sit in the Spending tab with a `void` Status. Senators can
also transfer money to one another (the "Transfer campaign funds" form;
`transfers.gs`): the only limit is the sender's balance, and a goal is
judged on the balance at the end of the session. Transfers show in both
senators' ledgers, in Money Watch, and in the Stats folds; a bad one is
voided the same way as a contribution.

**Student guides (the "guide (PDF)" links in the Filing Cabinet).**
Five short how-tos live in `files/guides/` (filing a bill; committee
assignments + referrals; committee agendas; recording votes, for
committee secretaries — linked from the Votes page; transferring
campaign funds). Their sources
are the HTML files in `guides/`; edit one there and re-print it to PDF
(the one-line Edge command is in `guides/README.md`). The link beside
each form is the `guides =` argument of that drawer in `forms.qmd`.
If a form question is renamed or added, update the matching guide the
same day, or students will follow stale instructions.

**Add a whole new form / role behavior.** This is the one "real
programming" task. The pattern to copy is the role checker, our
simplest complete example: `intake/apps-script/role_check.gs` builds
the form and handles submissions, plus one dispatch line in
`intake_workbook.gs`'s router (every form files into one workbook; a
single trigger routes by tab name). The data contract for every
existing form is written down in `intake/schemas.md`. Read those two,
then design with your AI assistant.

**Colors, fonts, look and feel.** All design lives in
`styles/brand.scss`. The role colors (senator red, lobbyist green,
journalist purple) are deliberate canon — used sparingly, only where
color distinguishes roles. One trap for sizing math: the site's root
font size is 17px, so `1rem` = 17px here, not the usual 16.

**Things you should not touch:** anything in `archive/` (frozen
history); the render list in `_quarto.yml` (it exists to keep repo
docs like this one off the public site — yes, `.md` files don't
render, but the principle stands); the privacy model (§1); and the
generated folders (`bills-pages/`, `senator-pages/`, `lobby-pages/`,
`journalist-pages/`) — they're rebuilt from scratch every render, so
edits there evaporate. To change those pages, change their generator
in `scripts/make_*.R`.

---

## 7. Working locally (only when you need it)

You need a local setup when a change is too big to eyeball from a
GitHub edit box — layout work, new pages, anything you want to *see*
before the world does.

Install, in order: [R](https://cran.r-project.org),
[RStudio](https://posit.co/download/rstudio-desktop/),
[Quarto](https://quarto.org/docs/get-started/), and
[Git](https://git-scm.com/downloads). Then clone the repository
(RStudio: File → New Project → Version Control → Git → paste
`https://github.com/capeucmerced/ucmlegsim.git`).

> **Put the clone in a plain local folder** — `C:\Users\you\ucmlegsim`
> or similar. **Not** inside Box, OneDrive, Dropbox, or Google Drive.
> Cloud-sync tools grab files mid-render and corrupt builds in
> maddening, random ways. (Ask the 2026 revamp how it knows.) GitHub
> itself is your backup; the clone needs no other syncing.

First render: open the project and run `quarto render` in the
Terminal tab. The first one is slow (every page executes; R will need
the packages listed in `.github/workflows/update-site.yml` —
`install.packages(...)` them when it complains). After that, Quarto's
freeze cache skips unchanged pages and re-renders take a couple of
minutes. Preview by opening `_site/index.html` in a browser. Render a
single page while iterating: `quarto render news.qmd`.

Then the git cycle: commit your changes with a short message and push
(RStudio's Git pane has buttons for all of it). The push triggers the
real build.

---

## 8. When something breaks

**The site stopped updating.** In order:
1. Actions tab — is the workflow *disabled*? (The 60-day sleep — one
   click to enable. This is the answer right after any break.)
2. Actions tab — is the newest run a red X? Open it, click the failed
   step, read the last ~30 lines. Copy them to your AI assistant with
   "this is a Quarto website built by GitHub Actions; here's the
   failing log." Most common causes: an R error from a data mismatch
   (e.g., a Roster senator name not in `senator_list.csv`), or a
   malformed CSV edit (a stray comma or quote).
3. Nothing red, nothing disabled? Hard-refresh the page
   (Ctrl+Shift+R) — you may be staring at your browser's cache.

**A form submission didn't do what it should** (bill didn't get
numbered, PDF didn't get filed): Apps Script editor → Executions (the
clock-ish icon). Find the failed run, read its log. Handler failures
also email the CAPE account automatically with the error. The row is
always safely in the sheet — fix the cause, then reprocess or
resubmit.

**Submissions land but no rebuild follows:** the token (§4). Check
Executions for a 401/403 on the rebuild call.

**The build fails at its first step, "Could not read …":** by design.
The first build step fetches every data source once (so all pages
agree), and it *stops the build* rather than publish pages with
missing data — the live site keeps serving the last good build. The
message is on the failed run's own page (no log-reading): it names the
source that could not be read and quotes what Google answered.

- `intake view "bills" (the gateway answered: The "Bills" tab has no
  column starting with "Timestamp" …)`: a header cell in row 1 of that
  tab was typed over (Dec 2026: a stray "mai" in Bills!A1 failed three
  builds in a row). Retype the header; the next build works.
- `(no answer: Timeout …)`: Google never responded. The next run
  usually works. If it keeps happening, open the gateway URL with
  `?view=` plus that name in a browser, and check Apps Script
  Executions.
- `vote sheet …`: the published-CSV links in `scripts/shared.R` (did
  the votes workbook get re-published or moved?).

The step stops at the first source it cannot read. A row with no valid
Timestamp never breaks a view: it is skipped, so a row you type by
hand into an intake tab is ignored until it has one. Rendering locally
with no internet: `LEGSIM_OFFLINE=1 quarto render` reuses the last
snapshot instead of fetching.

**A red X at "Deploy to GitHub Pages" after a green render:** GitHub's
side. `No artifacts named "github-pages" were found` means its API was
not yet listing the site uploaded seconds earlier (Dec 2026, twice in
one week). The workflow waits and retries once by itself; if the retry
fails too, the next build deploys. Nothing to fix.

**Vote tallies don't add up, or a vote tab grows "Column 13"-style
headers:** two Google Sheets *Table* quirks. A vote typed with a stray
space ("Aye ") was invisible to the old exact-match formulas — the site
now tolerates it, and so do the formulas once you rerun
`addVoteTallies()` in the Apps Script editor (rewrites Ayes/Present on
every tab; touches no vote). "Column N" is what a Table names a blank
header cell; `resyncVoteSheets()` deletes the empty ones. A senator
missing from a vote tab altogether is not on the Roster as a senator
(they have not registered yet) — resync after they do. A tab whose vote
cells have no Aye/No/Abstain dropdown: run `setupVoteSheets()` — it (and
every column sync) puts the dropdown on every senator column.

**The Wire is empty / "connects when the session begins":** the
gateway. Check `FEED_URL` in `js/feed.js` is the current `/exec` URL.
If someone redeployed the web app as a *new deployment*, the URL
changed — the rule is **Manage deployments → ✏ edit → New version**,
which keeps the same URL. If the URL truly changed, update it in
`js/feed.js` *and* `scripts/shared.R`, commit, push.

**You pushed something broken:** don't panic — the live site is still
serving the last good build. Fix forward (edit again) or revert: on
github.com, the commit page has a "Revert" button; locally,
`git revert HEAD` then push. Ask your AI assistant before improvising
with anything scarier (`reset`, `force`) — you almost never need
those.

**Something Google-side is deeply wrong** (workbook deleted, account
lockout): stop and contact the CAPE director. The workbooks are only
recoverable from Drive's trash within 30 days.

---

## 9. FAQ

**Q: I've never used git. What's the minimum I must understand?**
A repository is a folder whose entire history is saved. A *commit* is
a saved snapshot with a note; a *push* uploads your commits to GitHub.
That's genuinely enough: for most of your work, the GitHub website's
pencil-edit button commits and pushes in one step. Learn the rest only
when you set up locally (§7), and let RStudio's buttons do it.

**Q: Where is the data? Is there a database?**
No database. Three places, by kind: *site content* (senator/org/paper
lists, PDFs) = CSVs and files in the repo under `files/`; *everything
students submit* = tabs of the LegSim Intake workbook; *votes* = the
LegSim Votes workbook. If you're unsure where to fix something:
README.md's "Fixing things by hand" section is the router.

**Q: Can I really just edit the Google Sheet?**
Yes — it's designed for that. Edit or delete rows freely in intake
tabs (except Bills — see §5), fix vote cells in the votes workbook.
The site simply reflects the sheets on the next build.

**Q: The form dropdowns show the wrong people.**
Rerun `syncRosterDropdowns()` in the Apps Script editor. Dropdowns are
snapshots of the Roster, refreshed only when that function runs. (The
bill dropdowns are different — they append automatically as bills are
numbered.)

**Q: A student registered with the wrong account / registered twice.**
The account is the identity — everything keys off the email they
*submit forms with*. Keep whichever row has the account they'll
actually use, fill it, delete the other. If a senator switches
accounts after doc provisioning, update the Email cell, then either
re-share their two draft docs to the new address (open each doc →
Share) or blank the row's Bill Doc cells and rerun
`provisionBillDocs()` for fresh ones.

**Q: A student submitted a role profile but it isn't on the site.**
Almost always they uploaded before their Roster row was hooked up, so
the handler couldn't file it (the CAPE inbox got an error email at the
time). Now that the row exists, run `refileProfiles()` in the Apps
Script editor — it files every dropped upload and requests a rebuild.
No resubmission needed.

**Q: A senator filed a bill and the site shows nobody as author.**
Their Roster persona doesn't exactly match `senator_list.csv`
(spelling, spacing, middle names count). Fix the Roster row to match
the CSV letter-for-letter; next build heals.

**Q: Why do journalists' Wire posts show no student name?**
By design — the anonymity model (§1). Bylines are the outlet. If a
student's real name is appearing anywhere, their Roster name cells
were filled in; blank them.

**Q: Apps Script says "Sorry, unable to open the file."**
The multi-account gotcha (§2): open it from an incognito window signed
into only the CAPE account.

**Q: The hourly rebuild stopped over break. Broken?**
No — the 60-day sleep (§0, fact 2). Actions tab → the workflow → Enable.

**Q: How do I hand this to next year's TA?**
Have the director add their GitHub account as a collaborator, pass on
the CAPE Google login, walk the "Yearly turnover" runbook together,
and have them read this guide *before* the semester starts. Budget one
afternoon together; it saves a semester of confusion.

**Q: What's safe to ask AI to do versus doing myself?**
Great uses: explaining any file in this repo, diagnosing a build log,
drafting a CSV edit, writing/reviewing R or Apps Script changes
against the patterns here. Keep for yourself: anything touching the
CAPE account's credentials, deleting data, and the final click on
anything irreversible. Never paste the token, passwords, or student
emails into an AI tool — there is no legitimate reason a fix needs
them.

**Q: The site looks wrong only on my machine.**
Hard-refresh (Ctrl+Shift+R). The site's stylesheets change filenames
every build; browsers sometimes cling to a stale page that references
the old ones.

**Q: Who do I call?**
Access and accounts: the CAPE director. Everything else: the Actions
log, the Executions log, this guide's §8, and your AI assistant — in
that order. The original developer's contact is in the site footer as
a true last resort.
