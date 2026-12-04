# scripts/shared.R
# ---------------------------------------------------------------------------
# One place for everything used by more than one page or script:
# data locations, the vote-sheet URLs, committee names, and the functions
# that load senators/bills and clean vote sheets.
#
# Every top-level .qmd page and every scripts/make_*.R generator starts with:
#     source("scripts/shared.R")
#
# If a Google Sheet URL or a folder ever moves, this file is the only place
# that needs editing.
# ---------------------------------------------------------------------------

library(tidyverse)

# --- Where the data lives ---------------------------------------------------

BILLS_CSV     <- "files/csvs/bill_list.csv"
SENATORS_CSV  <- "files/csvs/senator_list.csv"
LOBBY_CSV     <- "files/csvs/lobbyist_list.csv"
JOURNALIST_CSV<- "files/csvs/journalist_list.csv"
CONTRIB_DIR   <- "files/csvs/lobbyist_contributions"

BILL_PDF_DIR      <- "files/pdfs/bills"
PREV_BILL_PDF_DIR <- "files/pdfs/previous_bills"
LETTERS_DIR       <- "files/pdfs/lobbyist_letters"
AGENDAS_DIR       <- "files/pdfs/agendas"
PROFILE_DIR       <- "files/pdfs/role_profiles"
SEN_PROFILE_DIR   <- "files/pdfs/role_profiles/senators"
LOBBY_PROFILE_DIR <- "files/pdfs/role_profiles/lobbyists"
JOUR_PROFILE_DIR  <- "files/pdfs/role_profiles/journalists"
STORIES_DIR       <- "files/stories"   # journalists' pieces, one subfolder per outlet

# Filename slug for a journalist outlet — MUST mirror the intake
# router's naming (intake_workbook.gs): lowercase, runs of non-
# alphanumerics to "_", trimmed. "The Press-Enterprise" -> the_press_enterprise
outlet_slug <- function(x) {
  gsub("^_+|_+$", "", gsub("[^a-z0-9]+", "_", tolower(trimws(x))))
}

# Where the generated pages go (created by the make_*.R scripts each render)
BILL_PAGES_DIR       <- "bills-pages"
SENATOR_PAGES_DIR    <- "senator-pages"
JOURNALIST_PAGES_DIR <- "journalist-pages"
LOBBY_PAGES_DIR   <- "lobby-pages"

# --- Live Google Sheets (published-to-web CSV links) ------------------------

# The five vote tally tabs (the dept's LegSim Votes 2026 workbook — these
# links change once a year at turnover). Names here are the committee
# codes used everywhere.
VOTE_SHEET_URLS <- c(
  lgl   = "https://docs.google.com/spreadsheets/d/e/2PACX-1vSJsQMxkEycDp8_wEucU9S-ZNxlC1ylRprZAMIFwvxM0P9tT3tOU-5uthfaMQR34AKEJyQ5_Fl3Z-sV/pub?gid=1874825266&single=true&output=csv",
  anr   = "https://docs.google.com/spreadsheets/d/e/2PACX-1vSJsQMxkEycDp8_wEucU9S-ZNxlC1ylRprZAMIFwvxM0P9tT3tOU-5uthfaMQR34AKEJyQ5_Fl3Z-sV/pub?gid=243814767&single=true&output=csv",
  blh   = "https://docs.google.com/spreadsheets/d/e/2PACX-1vSJsQMxkEycDp8_wEucU9S-ZNxlC1ylRprZAMIFwvxM0P9tT3tOU-5uthfaMQR34AKEJyQ5_Fl3Z-sV/pub?gid=711683643&single=true&output=csv",
  app   = "https://docs.google.com/spreadsheets/d/e/2PACX-1vSJsQMxkEycDp8_wEucU9S-ZNxlC1ylRprZAMIFwvxM0P9tT3tOU-5uthfaMQR34AKEJyQ5_Fl3Z-sV/pub?gid=890174714&single=true&output=csv",
  floor = "https://docs.google.com/spreadsheets/d/e/2PACX-1vSJsQMxkEycDp8_wEucU9S-ZNxlC1ylRprZAMIFwvxM0P9tT3tOU-5uthfaMQR34AKEJyQ5_Fl3Z-sV/pub?gid=1361712932&single=true&output=csv"
)

# Where votes are entered (link shown on the Votes page)
VOTE_ENTRY_URL <- "https://docs.google.com/spreadsheets/d/1chG6ZndlFIyY4aj1GdHC7iEejb23DJHEmnEucCedK2g/edit"

# --- 2026 intake sources (the Google Forms era) -----------------------------
# All intake data reaches the site through ONE Apps Script endpoint (see
# intake/apps-script/newsfeed_api.gs) that joins the roster SERVER-SIDE and
# strips emails before anything leaves Google. Intake tabs are never
# published to the web — every response tab contains submitter emails, so
# a published-CSV link would leak them. This URL is safe in public code
# precisely because its output is de-identified.
# The DEPARTMENT account's 2026 deployment (swapped from the beta
# Sep 2026; changes once a year at turnover — see intake/README.md).
INTAKE_API_URL <- "https://script.google.com/macros/s/AKfycbwcPcwt8LTJri6lBrbarYTzzxuMyDPSR5Ek1nNXrsAzLSDEinia3oXBgt9PEshfqEjoSw/exec"

# Which intake streams are live (their loaders merge rows in; the 2025
# fixture files stay alongside until the semester-start data reset)
INTAKE_LIVE <- c("spending", "letters", "bills", "profiles", "editions",
                 "agendas", "assignments", "referrals", "forms", "stories",
                 "transfers")

# One data snapshot per BUILD. Every rendered page is its own R session,
# so without a shared cache a build hits the gateway ~100 times in minutes
# (Apps Script starts answering bursts with an HTML interstitial instead
# of JSON) — and, worse, pages rendered half an hour apart in one build
# bake DIFFERENT data: the senator pages (generated at minute 0) and the
# Senators table (rendered near the end) used to disagree about
# fundraising whenever filings landed mid-build or a late re-fetch flaked.
#
# The rule now: scripts/build_data_snapshot.R (the first pre-render step)
# wipes these caches and fetches everything ONCE; the TTL below only has
# to outlast a build (~45 min worst case), so every session of the build
# reads the same snapshot from disk (.quarto/, gitignored). Freshness
# comes from the wipe at the start of the NEXT build, not from the TTL.
BUILD_CACHE_TTL  <- 2 * 60 * 60   # seconds; must comfortably exceed one build
INTAKE_CACHE_DIR <- file.path(".quarto", "intake-cache")
SHEET_CACHE_DIR  <- file.path(".quarto", "sheet-cache")

# Why the newest fetch of a source failed, by view name or sheet URL. The
# build's failure message quotes it (scripts/build_data_snapshot.R), so a
# failed run's page says what broke without anyone opening a log.
FETCH_FAIL_REASON <- new.env()

# An Apps Script error page (HTML) reduced to the message it carries.
gateway_error_text <- function(html) {
  tryCatch({
    x <- iconv(html, "UTF-8", "UTF-8", sub = "")
    x <- gsub("(?is)<(style|script)\\b.*?</\\1>", " ", x, perl = TRUE)
    x <- gsub("<[^>]*>", " ", x)
    for (e in list(c("&quot;", "\""), c("&#39;", "'"), c("&lt;", "<"),
                   c("&gt;", ">"), c("&nbsp;", " "), c("&amp;", "&"))) {
      x <- gsub(e[1], e[2], x, fixed = TRUE)
    }
    x <- sub("^Error ", "", trimws(gsub("\\s+", " ", x)))   # the page's title
    if (!nzchar(x)) return("an empty page")
    if (nchar(x) > 300) paste0(substr(x, 1, 300), "...") else x
  }, error = function(e) "a page that could not be read")
}

# Fetch one gateway view (with retries — a single flaky response must not
# silently become "no data"), through the per-build snapshot cache.
read_intake_json <- function(view) {
  cache_file <- file.path(INTAKE_CACHE_DIR, paste0(view, ".json"))
  if (file.exists(cache_file) &&
      difftime(Sys.time(), file.mtime(cache_file), units = "secs") < BUILD_CACHE_TTL) {
    return(jsonlite::fromJSON(cache_file))
  }

  why <- ""
  for (attempt in 1:3) {
    # curl (not base url connections): Apps Script answers through a
    # redirect that base R handles unreliably, and wants a user agent.
    # The time limit: Google itself stops a gateway request at six
    # minutes, so past that nothing is coming. (With no limit, a build in
    # Dec 2026 sat for an hour on requests Google never answered.)
    h <- curl::new_handle(followlocation = TRUE, useragent = "ucmlegsim-build/1.0",
                          connecttimeout = 30L, timeout = 400L)
    resp <- tryCatch(
      curl::curl_fetch_memory(paste0(INTAKE_API_URL, "?view=", view), handle = h),
      error = function(e) e)

    if (inherits(resp, "error")) {
      why <- paste0("no answer: ", conditionMessage(resp))
    } else {
      txt <- tryCatch(rawToChar(resp$content), error = function(e) "")
      if (startsWith(trimws(txt), "{")) {
        j <- tryCatch(jsonlite::fromJSON(txt), error = function(e) NULL)
        if (!is.null(j)) {
          if (!dir.exists(INTAKE_CACHE_DIR)) dir.create(INTAKE_CACHE_DIR, recursive = TRUE)
          writeLines(txt, cache_file, useBytes = TRUE)
          return(j)
        }
        why <- "the gateway's answer was not valid JSON"
      } else {
        why <- paste0("the gateway answered: ", gateway_error_text(txt))
      }
    }
    if (attempt < 3) Sys.sleep(2 * attempt)
  }
  assign(view, why, envir = FETCH_FAIL_REASON)
  message("WARNING: intake endpoint gave no usable JSON after 3 tries — view: ", view,
          " (", why, ")")
  NULL
}

# Contributions filed through the 2026 Spending form, reshaped to the same
# columns as the fixture contributions. The endpoint has already resolved
# each submitter to their org and dropped the email.
load_intake_contributions <- function() {
  if (!"spending" %in% INTAKE_LIVE) return(data.frame())
  j <- read_intake_json("spending")
  if (is.null(j) || length(j$contributions) == 0) return(data.frame())

  lobbys <- read.csv(LOBBY_CSV) |> mutate(Code = toupper(Code))

  as.data.frame(j$contributions) |>
    transmute(
      Date = as.Date(substr(time, 1, 10)),
      Recipient.Name = as.character(recipient),
      Recipient.District = suppressWarnings(as.integer(district)),
      Contribution = suppressWarnings(as.numeric(amount)),
      Lobby_Code = toupper(as.character(org))
    ) |>
    filter(!is.na(Contribution)) |>
    left_join(lobbys |> select(Code, Lobby), by = c("Lobby_Code" = "Code")) |>
    mutate(Lobby = ifelse(is.na(Lobby), Lobby_Code, Lobby))
}

# Senator-to-senator transfers filed through the Transfer form, from the
# gateway's transfers view: one row per transfer, both parties as
# districts. Money moves between coffers; the lobby-side totals never
# change. Always returns the typed frame, so day one needs no special case.
load_intake_transfers <- function() {
  if (!"transfers" %in% INTAKE_LIVE) return(empty_transfers())
  j <- read_intake_json("transfers")
  if (is.null(j) || length(j$transfers) == 0) return(empty_transfers())
  as.data.frame(j$transfers) |>
    transmute(
      Date          = as.Date(substr(time, 1, 10)),
      From.District = suppressWarnings(as.integer(from)),
      To.District   = suppressWarnings(as.integer(to)),
      Amount        = suppressWarnings(as.numeric(amount))
    ) |>
    filter(!is.na(From.District), !is.na(To.District), !is.na(Amount))
}

empty_transfers <- function() {
  data.frame(Date = as.Date(character()), From.District = integer(),
             To.District = integer(), Amount = numeric())
}

# --- Names --------------------------------------------------------------

# Committee codes -> full display names
COMMITTEE_NAMES <- c(
  lgl   = "Local Government and Labor",
  anr   = "Agriculture and Natural Resources",
  blh   = "Business, Law, and Health",
  app   = "Appropriations",
  floor = "Floor"
)

# --- Page URLs ----------------------------------------------------------------
# One place for "link to this senator / org / outlet / committee". rel is
# the path back to the site root: "" from a top-level page, "../" from a
# generated page. Each returns NA when there is nothing to link to, which
# link_cell() and the callers render as plain text.

senator_url <- function(district, rel = "") {
  ifelse(is.na(district), NA_character_,
         sprintf("%s%s/district_%s.html", rel, SENATOR_PAGES_DIR, district))
}

lobby_url <- function(code, rel = "") {
  ifelse(is.na(code) | code == "", NA_character_,
         sprintf("%s%s/%s.html", rel, LOBBY_PAGES_DIR, toupper(code)))
}

outlet_url <- function(outlet, rel = "") {
  ifelse(is.na(outlet) | outlet == "", NA_character_,
         sprintf("%s%s/%s.html", rel, JOURNALIST_PAGES_DIR, outlet_slug(outlet)))
}

# Committee tabs: committees.html#tab-agriculture-and-natural-resources
# opens that tab (js/tabs.js turns "#tab-<label>" into a click on the tab
# whose label slugifies the same way). Takes a committee CODE ("anr").
tab_slug <- function(label) {
  gsub("^-+|-+$", "", gsub("[^a-z0-9]+", "-", tolower(label)))
}
committee_url <- function(code, rel = "") {
  nm <- unname(COMMITTEE_NAMES[code])
  ifelse(is.na(nm), NA_character_, sprintf("%scommittees.html#tab-%s", rel, tab_slug(nm)))
}
leadership_url <- function(rel = "") paste0(rel, "committees.html#leadership")

# HTML link, or the escaped text alone when there is no URL
html_link <- function(text, url) {
  t <- htmltools::htmlEscape(text)
  ifelse(is.na(url), t, sprintf('<a href="%s">%s</a>', url, t))
}

# --- Small helpers ----------------------------------------------------------

# The house interactive table. Direct reactable (not gt's interactive
# mode) so column TYPES drive sorting: numbers sort as numbers, Dates as
# dates — gt hands reactable pre-rendered strings, which is why "SB-10"
# sorted before "SB-2". Styling comes from styles/brand.scss, which
# targets reactable's classes.
#
#   legsim_table(df,
#     columns = list(col = reactable::colDef(...)),
#     searchable = TRUE, page_size = 20)
#
# For a linked column that must sort numerically, keep the column numeric
# and draw the link in a cell renderer:
#   colDef(name = "Bill", cell = link_cell("SB-", urls))
link_cell <- function(prefix, urls) {
  force(urls)
  function(value, index) {
    if (is.na(urls[index])) return(paste0(prefix, value))  # no page: plain text
    htmltools::tags$a(href = urls[index], paste0(prefix, value))
  }
}

legsim_table <- function(data, columns = list(), searchable = TRUE,
                         page_size = 20, ...) {
  reactable::reactable(
    data,
    columns = columns,
    searchable = searchable,
    sortable = TRUE,
    highlight = TRUE,
    defaultPageSize = page_size,
    showPageSizeOptions = FALSE,
    defaultColDef = reactable::colDef(na = ""),
    ...
  )
}

# Date columns: pass real Date objects and give the colDef
# format = LEGSIM_DATE — sorts chronologically, displays like 12/5/25.
LEGSIM_DATE <- reactable::colFormat(date = TRUE, locales = "en-US")

# The build time as students read it: Pacific time, "Oct 30, 4:03 PM PDT".
# The site builds on GitHub's servers, which run on UTC — a bare
# format(Sys.time()) stamped pages seven hours ahead of California.
build_stamp <- function(when = Sys.time()) {
  tz <- "America/Los_Angeles"
  paste0(format(when, "%b %d, ", tz = tz),
         sub("^0", "", format(when, "%I:%M %p", tz = tz)),
         " ", format(when, "%Z", tz = tz))
}

# Read a published Google Sheet without letting one bad fetch kill the whole
# site build. On any error this returns an empty data frame, which every
# downstream table treats as "no data yet".
#
# Successful reads land in the per-build snapshot cache (see the note above
# read_intake_json): the vote sheets change all class long, and pages
# rendered at minute 0 and minute 25 of one build must still agree on them.
# Failures are never cached — a later session retries the network.

# Cache filename for a sheet URL: its last 60 alphanumerics, which always
# include the gid, so every published tab gets a distinct file.
sheet_cache_file <- function(url) {
  key <- gsub("[^A-Za-z0-9]", "", url)
  key <- substr(key, max(1, nchar(key) - 59), nchar(key))
  file.path(SHEET_CACHE_DIR, paste0(key, ".csv"))
}

read_sheet_safe <- function(url) {
  cf <- sheet_cache_file(url)
  if (file.exists(cf) &&
      difftime(Sys.time(), file.mtime(cf), units = "secs") < BUILD_CACHE_TTL) {
    return(read.csv(cf))
  }
  tryCatch({
    d <- read.csv(url)
    if (!dir.exists(SHEET_CACHE_DIR)) dir.create(SHEET_CACHE_DIR, recursive = TRUE)
    write.csv(d, cf, row.names = FALSE)
    d
  },
    error = function(e) {
      assign(url, conditionMessage(e), envir = FETCH_FAIL_REASON)
      message("WARNING: could not read sheet (", conditionMessage(e), ") — continuing with no data: ", url)
      data.frame()
    }
  )
}

# --- Senators ---------------------------------------------------------------

# Read the senator roster and add the standard derived columns every page uses:
#   Name        "First Last" (single spaces)
#   name_join   "firstlast" lowercased, no spaces — for joining with bills
#   name_link   "last_name" lowercased, spaces -> underscores — for file names
#   name_period make.names() version of Name — how R writes their vote column
load_senators <- function() {
  s <- read.csv(SENATORS_CSV) |>
    mutate(
      Name        = trimws(gsub("\\s+", " ", paste(First.Name, Last.Name))),
      name_join   = tolower(gsub(" ", "", paste0(First.Name, Last.Name))),
      name_link   = tolower(gsub(" ", "_", Last.Name)),
      name_period = make.names(Name)
    )

  # Once assignments have been submitted through the intake form, they are
  # the live truth: the CSV's Committee/Chair/Vice Chair/Leadership
  # columns are overridden wholesale (the CSV keeps only the personas).
  a <- load_intake_assignments()
  if (!is.null(a)) {
    s$Leadership <- ""
    s$Committee  <- ""
    s$Chair      <- ""
    s$Vice.Chair <- ""
    cm <- as.data.frame(a$committees)
    for (k in seq_len(nrow(cm))) {
      code <- cm$code[k]
      mem  <- unique(c(cm$chair[k], cm$vice[k], unlist(cm$members[k])))
      mem  <- mem[!is.na(mem)]
      hit  <- s$District %in% mem
      s$Committee[hit] <- ifelse(s$Committee[hit] == "", code,
                                 paste0(s$Committee[hit], ";", code))
      if (!is.na(cm$chair[k])) s$Chair[s$District == cm$chair[k]] <- code
      if (!is.na(cm$vice[k]))  s$Vice.Chair[s$District == cm$vice[k]] <- code
    }
    led <- a$leadership
    if (!is.null(led$protem)   && !is.na(led$protem))
      s$Leadership[s$District == led$protem] <- "Pro Tem"
    if (!is.null(led$majority) && !is.na(led$majority))
      s$Leadership[s$District == led$majority] <- "Majority Leader"
    if (!is.null(led$minority) && !is.na(led$minority))
      s$Leadership[s$District == led$minority] <- "Minority Leader"
    if (!is.null(led$majwhip)  && !is.na(led$majwhip))
      s$Leadership[s$District == led$majwhip]  <- "Majority Whip"
    if (!is.null(led$minwhip)  && !is.na(led$minwhip))
      s$Leadership[s$District == led$minwhip]  <- "Minority Whip"
    if (!is.null(led$mindep)   && !is.na(led$mindep))
      s$Leadership[s$District == led$mindep]   <- "Minority Deputy Whip"
  }
  s
}

# The newest committee-assignments submission, from the gateway (NULL
# until one exists). Districts only; fetched once per R session.
load_intake_assignments <- function() {
  cached <- getOption("legsim.assignments")
  if (!is.null(cached)) return(if (identical(cached, "none")) NULL else cached)
  a <- NULL
  if ("assignments" %in% INTAKE_LIVE) {
    j <- read_intake_json("assignments")
    if (!is.null(j) && !is.null(j$assignments) &&
        length(j$assignments$committees) > 0) a <- j$assignments
  }
  options(legsim.assignments = if (is.null(a)) "none" else a)
  a
}

# Bill referrals as a named vector: names are SB numbers, values are
# committee codes ("76" -> "lgl"). NULL until any exist.
load_intake_referrals <- function() {
  cached <- getOption("legsim.referrals")
  if (!is.null(cached)) return(if (identical(cached, "none")) NULL else cached)
  r <- NULL
  if ("referrals" %in% INTAKE_LIVE) {
    j <- read_intake_json("referrals")
    if (!is.null(j) && length(j$referrals) > 0) {
      d <- as.data.frame(j$referrals)
      r <- setNames(as.character(d$committee), as.character(d$sb))
    }
  }
  options(legsim.referrals = if (is.null(r)) "none" else r)
  r
}

# Every intake form's public URL, keyed by its tab name ("Bills",
# "Letters", "Agenda LGL", ...). The gateway builds this from the form
# ids the builder stored, so links never need hand-updating — not even
# at yearly turnover. NA-safe accessor: form_url("Bills").
load_form_urls <- function() {
  cached <- getOption("legsim.formurls")
  if (!is.null(cached)) return(if (identical(cached, "none")) NULL else cached)
  u <- NULL
  if ("forms" %in% INTAKE_LIVE) {
    j <- read_intake_json("forms")
    if (!is.null(j) && length(j$forms) > 0) u <- unlist(j$forms)
  }
  options(legsim.formurls = if (is.null(u)) "none" else u)
  u
}
form_url <- function(tab) {
  u <- load_form_urls()
  if (!is.null(u) && tab %in% names(u)) unname(u[[tab]]) else NA_character_
}

# The name vectors used when counting votes. R replaces spaces/hyphens with
# periods in column names, so vote sheets are always handled via the
# "period" versions and renamed back for display at the end.
senator_name_sets <- function(senators) {
  list(
    s_names        = senators$Name,
    s_names_period = senators$name_period,
    d_sen          = senators$Name[senators$Party == "D"],
    d_sen_period   = senators$name_period[senators$Party == "D"],
    r_sen          = senators$Name[senators$Party == "R"],
    r_sen_period   = senators$name_period[senators$Party == "R"]
  )
}

# --- Bills ------------------------------------------------------------------

# Read the bill list and add the standard derived columns:
#   name         author's "First Last"
#   name_join    join key matching load_senators()$name_join
#   bill_measure "SB-12" (display)   url_slug "LASTNAME_SB12" (file/page names)
# Combines the 2025 fixture list with bills filed through the 2026 form.
load_bills <- function() {
  fixture <- read.csv(BILLS_CSV)
  # After the yearly reset the CSV is header-only, and read.csv types the
  # empty columns as logical — binding that to real intake rows errors.
  # An empty side simply doesn't participate.
  if (nrow(fixture) > 0) {
    fixture <- fixture |>
      mutate(
        name         = trimws(gsub("\\s+", " ", paste(First.Name, Last.Name))),
        name_join    = tolower(gsub(" ", "", paste0(First.Name, Last.Name))),
        bill_measure = paste0("SB-", bill_number),
        url_slug     = paste0(toupper(gsub(" ", "_", Last.Name)), "_SB", bill_number),
        committee    = ifelse(committee == "" | is.na(committee), "Unassigned", committee),
        # A blank fiscal flag counts as "No" (admin can correct the sheet)
        appropriations = ifelse(!is.na(appropriations) & appropriations == 1, "Yes", "No")
      )
  }
  intake <- load_intake_bills()
  if (nrow(fixture) == 0 && nrow(intake) == 0) return(empty_bills())
  if (nrow(fixture) == 0) return(intake)
  if (nrow(intake) == 0) return(fixture)
  bind_rows(fixture, intake)
}

# The typed zero-row bill frame: day one of a session, before anything
# is filed. Every consumer (tables, generators, trackers) can arrange,
# join, and filter it without special cases.
empty_bills <- function() {
  data.frame(
    bill_number = integer(), title = character(),
    First.Name = character(), Last.Name = character(),
    lobbyist = character(), committee = character(),
    appropriations = character(), digest = character(),
    topic = character(), topic2 = character(), name = character(), name_join = character(),
    bill_measure = character(), url_slug = character()
  )
}

# Bills filed through the 2026 form, from the gateway's bills view,
# shaped like the fixture rows. Also downloads each bill's assembled PDF
# into BILL_PDF_DIR under the conventional name (once per R session).
load_intake_bills <- function() {
  if (!"bills" %in% INTAKE_LIVE) return(data.frame())
  j <- read_intake_json("bills")
  if (is.null(j) || length(j$bills) == 0) return(data.frame())

  rows <- as.data.frame(j$bills) |>
    transmute(
      bill_number  = suppressWarnings(as.integer(sb)),
      title        = as.character(subject),
      First.Name   = as.character(first),
      Last.Name    = as.character(last),
      lobbyist     = NA_character_,
      committee    = "Unassigned",   # referrals come later in the process
      appropriations = ifelse(grepl("Appropriation", as.character(flags)), "Yes", "No"),
      digest       = as.character(digest),
      topic        = as.character(topic),
      topic2       = as.character(topic2),
      name         = trimws(gsub("\\s+", " ", paste(First.Name, Last.Name))),
      name_join    = tolower(gsub(" ", "", paste0(First.Name, Last.Name))),
      bill_measure = paste0("SB-", bill_number),
      url_slug     = paste0(toupper(gsub(" ", "_", Last.Name)), "_SB", bill_number),
      file_id      = as.character(fileId)
    ) |>
    filter(!is.na(bill_number))

  # Referrals move intake bills out of "Unassigned" and into their policy
  # committee (full name, same format the fixture list uses)
  ref <- load_intake_referrals()
  if (!is.null(ref) && nrow(rows) > 0) {
    hit <- as.character(rows$bill_number) %in% names(ref)
    rows$committee[hit] <-
      unname(COMMITTEE_NAMES[ref[as.character(rows$bill_number[hit])]])
  }

  # Fetch the assembled PDFs so links and iframes work like fixtures'.
  # dir.create: after the yearly fixture reset these directories are
  # empty, so a fresh checkout (CI) doesn't have them at all.
  if (!isTRUE(getOption("legsim.bills_synced"))) {
    for (d in c(BILL_PDF_DIR, PREV_BILL_PDF_DIR)) {
      if (!dir.exists(d)) dir.create(d, recursive = TRUE)
    }
    for (i in seq_len(nrow(rows))) {
      if (rows$file_id[i] == "") next
      dest <- file.path(BILL_PDF_DIR, paste0(rows$url_slug[i], ".pdf"))
      tryCatch(
        curl::curl_download(
          paste0("https://drive.google.com/uc?export=download&id=", rows$file_id[i]),
          dest, quiet = TRUE
        ),
        error = function(e) message("WARNING: could not fetch bill PDF ",
                                    rows$url_slug[i], ": ", conditionMessage(e))
      )
    }

    # Archived pre-amendment versions (the "prev" list on each bill) fill
    # PREV_BILL_PDF_DIR so bill pages get their Previous Text tab. An
    # archived version never changes, so an existing file is skipped —
    # which is why a bad download (an unshared file returns a sign-in
    # HTML page, not a PDF) must be deleted, or it would stick forever.
    is_pdf <- function(path) {
      identical(tryCatch(readBin(path, "raw", n = 4), error = function(e) raw(0)),
                charToRaw("%PDF"))
    }
    raw_bills <- as.data.frame(j$bills)
    if ("prev" %in% names(raw_bills)) {
      for (i in seq_len(nrow(raw_bills))) {
        p <- raw_bills$prev[[i]]
        if (is.null(p) || NROW(p) == 0) next
        slug <- paste0(toupper(gsub(" ", "_", raw_bills$last[i])),
                       "_SB", as.integer(raw_bills$sb[i]))
        for (k in seq_len(NROW(p))) {
          dest <- file.path(PREV_BILL_PDF_DIR, paste0(slug, "_v", p$v[k], ".pdf"))
          if (file.exists(dest) && is_pdf(dest)) next
          tryCatch({
            curl::curl_download(
              paste0("https://drive.google.com/uc?export=download&id=", p$id[k]),
              dest, quiet = TRUE
            )
            if (!is_pdf(dest)) {
              unlink(dest)
              message("WARNING: previous bill version ", basename(dest),
                      " is not shared (got a sign-in page); skipped.")
            }
          },
          error = function(e) message("WARNING: could not fetch previous bill version ",
                                      basename(dest), ": ", conditionMessage(e)))
        }
      }
    }
    options(legsim.bills_synced = TRUE)
  }

  rows |> select(-file_id)
}

# Newspaper editions filed through the 2026 form, via the gateway (the
# Editions tab carries submitter emails, so it is never published to the
# web — same privacy rule as every intake tab). Shaped like the old
# hand-kept sheet the News/Home pages already read: Edition, Link, Date.
load_intake_editions <- function() {
  if (!"editions" %in% INTAKE_LIVE) return(data.frame())
  j <- read_intake_json("editions")
  if (is.null(j) || length(j$editions) == 0) return(data.frame())

  as.data.frame(j$editions) |>
    transmute(
      Edition = as.character(edition),
      # Journalists often type bare domains; a protocol-less href would
      # render as a broken relative link
      Link    = ifelse(!nzchar(link) | grepl("^https?://", link),
                       as.character(link), paste0("https://", link)),
      Date    = format(as.Date(substr(as.character(time), 1, 10)), "%b %d"),
      Outlet  = as.character(outlet)
    )
}

# --- Votes ------------------------------------------------------------------

# Clean one raw vote sheet into the standard shape used everywhere.
#
# Input: the raw data frame from a vote tab (one row per vote taken; one
# column per senator, in R's period-separated form). Returns NULL for an
# empty sheet. Otherwise adds, per row:
#   Vote                "12-3-1-2"  (Aye-No-Abstain-Absent, whole chamber)
#   Dem_vote/Rep_vote   the same, per party
#   Dem_percent(_sign)  % Aye among that party's members PRESENT
#                       (Aye + No + Abstain; absences don't count against)
#   Dem_choice/Rep_choice  the party's plurality position on the vote
# and parses Date into a real date (accepts 10/17/25 or 10/17/2025).
#
# Two completeness rules, both for the moment a build catches a sheet
# mid-class:
#   - a row where NOBODY has voted yet is a roll call being SET UP (the
#     chair types Bill/Date before voting opens), not a vote — it is
#     dropped until at least one vote lands, instead of publishing
#     "Failed, 0-0-0-40" for an hour;
#   - a blank Result is "not recorded (yet)", never a result: it becomes
#     NA so nothing downstream (the bill tracker above all) can read an
#     empty cell as a failure.
#
# Vote cells are normalized first (see normalize_vote): a stray space or
# odd capitalization in a sheet cell must never make a vote vanish.

# "Aye " / "aye" / "ABSTAIN" -> "Aye" / "Aye" / "Abstain". Anything that is
# not one of the three tokens after trimming is passed through unchanged
# (it then counts as neither a vote nor an absence, which is the honest
# reading of a cell nobody can interpret).
normalize_vote <- function(x) {
  x <- trimws(as.character(x))
  key <- tolower(x)
  fixed <- c(aye = "Aye", no = "No", abstain = "Abstain")
  ifelse(!is.na(key) & key %in% names(fixed), unname(fixed[key]), x)
}

clean_votes <- function(dat, ns) {
  if (is.null(dat) || nrow(dat) == 0) return(NULL)

  pct <- function(yes, no, abstain) round(yes / (yes + no + abstain) * 100)

  out <- dat |>
    mutate(across(any_of(ns$s_names_period), normalize_vote)) |>
    filter(!is.na(Bill) & Bill != "") |>
    rowwise() |>
    mutate(
      Date    = lubridate::mdy(Date),
      # Chairs type bill numbers in many shapes ("SB-31", "SB 31", "sb31",
      # bare "31"). Canonicalize to "SB-<n>" so joins against bill_measure,
      # the status tracker, and numeric sorting never miss a vote.
      Bill    = ifelse(grepl("[0-9]", as.character(Bill)),
                       paste0("SB-", as.integer(gsub("\\D+", "", as.character(Bill)))),
                       as.character(Bill)),
      yes     = sum(c_across(any_of(ns$s_names_period)) == "Aye", na.rm = TRUE),
      no      = sum(c_across(any_of(ns$s_names_period)) == "No", na.rm = TRUE),
      abstain = sum(c_across(any_of(ns$s_names_period)) == "Abstain", na.rm = TRUE),
      absent  = sum(c_across(any_of(ns$s_names_period)) == "" | is.na(c_across(any_of(ns$s_names_period)))),
      Vote    = paste(yes, no, abstain, absent, sep = "-"),

      d_yes     = sum(c_across(any_of(ns$d_sen_period)) == "Aye", na.rm = TRUE),
      d_no      = sum(c_across(any_of(ns$d_sen_period)) == "No", na.rm = TRUE),
      d_abstain = sum(c_across(any_of(ns$d_sen_period)) == "Abstain", na.rm = TRUE),
      d_absent  = sum(c_across(any_of(ns$d_sen_period)) == "" | is.na(c_across(any_of(ns$d_sen_period)))),
      Dem_vote  = paste(d_yes, d_no, d_abstain, d_absent, sep = "-"),
      Dem_percent      = pct(d_yes, d_no, d_abstain),
      Dem_percent_sign = ifelse(is.nan(Dem_percent), "NA", paste0(Dem_percent, "%")),
      Dem_choice = case_when(
        pmax(d_yes, d_no, d_abstain) == d_yes ~ "Aye",
        pmax(d_yes, d_no, d_abstain) == d_no ~ "No",
        TRUE ~ "Abstain"
      ),

      r_yes     = sum(c_across(any_of(ns$r_sen_period)) == "Aye", na.rm = TRUE),
      r_no      = sum(c_across(any_of(ns$r_sen_period)) == "No", na.rm = TRUE),
      r_abstain = sum(c_across(any_of(ns$r_sen_period)) == "Abstain", na.rm = TRUE),
      r_absent  = sum(c_across(any_of(ns$r_sen_period)) == "" | is.na(c_across(any_of(ns$r_sen_period)))),
      Rep_vote  = paste(r_yes, r_no, r_abstain, r_absent, sep = "-"),
      Rep_percent      = pct(r_yes, r_no, r_abstain),
      Rep_percent_sign = ifelse(is.nan(Rep_percent), "NA", paste0(Rep_percent, "%")),
      Rep_choice = case_when(
        pmax(r_yes, r_no, r_abstain) == r_yes ~ "Aye",
        pmax(r_yes, r_no, r_abstain) == r_no ~ "No",
        TRUE ~ "Abstain"
      )
    ) |>
    ungroup()

  # Blank Result -> NA (chairs fill Result in after announcing the outcome)
  if (!"Result" %in% names(out)) out$Result <- NA_character_
  out$Result <- ifelse(trimws(as.character(out$Result)) == "",
                       NA_character_, as.character(out$Result))

  # Drop set-up rows: Bill/Date entered but no votes cast yet
  out |> filter(yes + no + abstain > 0)
}

# Fetch and clean all five vote tabs at once. Returns a named list
# (lgl, anr, blh, app, floor) containing only the tabs that have data.
load_all_votes <- function(ns) {
  votes <- lapply(VOTE_SHEET_URLS, function(u) clean_votes(read_sheet_safe(u), ns))
  votes[!sapply(votes, is.null)]
}

# --- Bill status (the tracker) ----------------------------------------------

# The bill list's committee column holds full names typed by hand
# ("Local Government & Labor"); map them back to committee codes loosely.
committee_code_from_name <- function(name) {
  n <- tolower(gsub("&", "and", name))
  hit <- sapply(names(COMMITTEE_NAMES), function(code) {
    grepl(substr(tolower(COMMITTEE_NAMES[code]), 1, 12), n, fixed = TRUE)
  })
  if (any(hit)) names(COMMITTEE_NAMES)[which(hit)[1]] else NA_character_
}

# Derive each bill's position in the process from records that already
# exist — nobody enters "status" anywhere. Adds these columns:
#   policy_result / app_result / floor_result  (latest vote result per stage)
#   status        one label: Introduced / In Committee / To Appropriations /
#                 To Floor / Passed Senate / Failed — <stage>
# A bill that never gets a committee vote simply stays "In Committee".
bill_statuses <- function(bills, votes) {
  rows <- if (length(votes) > 0) bind_rows(votes, .id = "source") else data.frame()

  latest_result <- function(bm, srcs) {
    if (nrow(rows) == 0) return(NA_character_)
    r <- rows |> filter(Bill == bm, source %in% srcs) |> arrange(desc(Date))
    if (nrow(r) == 0) NA_character_ else as.character(r$Result[1])
  }
  passed <- function(x) !is.na(x) & grepl("pass", x, ignore.case = TRUE)

  bills |>
    rowwise() |>
    mutate(
      policy_result = latest_result(bill_measure, c("lgl", "anr", "blh")),
      app_result    = latest_result(bill_measure, "app"),
      floor_result  = latest_result(bill_measure, "floor")
    ) |>
    ungroup() |>
    mutate(
      status = case_when(
        passed(floor_result)                                ~ "Passed Senate",
        !is.na(floor_result)                                ~ "Failed — Floor",
        passed(app_result)                                  ~ "To Floor",
        !is.na(app_result)                                  ~ "Failed — Appropriations",
        passed(policy_result) & appropriations == "Yes"     ~ "To Appropriations",
        passed(policy_result)                               ~ "To Floor",
        !is.na(policy_result)                               ~ "Failed — Committee",
        committee != "Unassigned"                           ~ "In Committee",
        TRUE                                                ~ "Introduced"
      )
    )
}

# --- Lobbyist letters -------------------------------------------------------

# The four letter positions and their filename tokens. A letter file is
# named ORG_SB12_<token>.pdf, e.g. SC_SB12_oua.pdf. (2025 files only used
# support/oppose; all four are accepted going forward.)
LETTER_POSITIONS <- c(
  support = "Support",
  sia     = "Support If Amended",
  oua     = "Oppose Unless Amended",
  oppose  = "Oppose"
)

# Letters filed through the 2026 form, from the gateway's letters view.
# Rows carry org/bill/position/file id (no emails); the conventional
# filename is composed here so everything downstream stays unchanged.
load_intake_letters <- function() {
  cached <- getOption("legsim.intake_letters")
  if (!is.null(cached)) return(cached)
  out <- data.frame()
  if ("letters" %in% INTAKE_LIVE) {
    j <- read_intake_json("letters")
    if (!is.null(j) && length(j$letters) > 0) {
      d <- as.data.frame(j$letters)
      if (!"time" %in% names(d)) d$time <- NA_character_
      out <- d |>
        transmute(
          org_code    = toupper(as.character(org)),
          bill_number = suppressWarnings(as.integer(bill)),
          token       = names(LETTER_POSITIONS)[match(as.character(position), LETTER_POSITIONS)],
          file_id     = as.character(fileId),
          # Filing day in California time (the gateway sends UTC instants)
          filed       = as.Date(as.POSIXct(as.character(time), format = "%Y-%m-%dT%H:%M:%OSZ",
                                           tz = "UTC"), tz = "America/Los_Angeles")
        ) |>
        filter(!is.na(bill_number) & !is.na(token) & file_id != "") |>
        mutate(filename = paste0(org_code, "_SB", bill_number, "_", token, ".pdf"))
    }
  }
  options(legsim.intake_letters = out)
  out
}

# Download filed letter PDFs into the letters folder so links and the
# filename-based scan work exactly as with the fixture files. Runs once
# per R session. CI builds start from a clean checkout, so superseded
# letters disappear there automatically; a local working copy may keep a
# stray until deleted by hand.
sync_intake_letters <- function() {
  if (isTRUE(getOption("legsim.letters_synced"))) return(invisible())
  rows <- load_intake_letters()
  if (nrow(rows) > 0) {
    if (!dir.exists(LETTERS_DIR)) dir.create(LETTERS_DIR, recursive = TRUE)
    for (i in seq_len(nrow(rows))) {
      dest <- file.path(LETTERS_DIR, rows$filename[i])
      tryCatch(
        curl::curl_download(
          paste0("https://drive.google.com/uc?export=download&id=", rows$file_id[i]),
          dest, quiet = TRUE
        ),
        error = function(e) message("WARNING: could not fetch letter ",
                                    rows$filename[i], ": ", conditionMessage(e))
      )
    }
  }
  options(legsim.letters_synced = TRUE)
  invisible()
}

# Role-profile PDFs (senators / lobbyists / journalists) from the gateway's
# profiles view into files/pdfs/role_profiles/<role>/. A resubmitted
# profile keeps the same canonical name, so downloads always overwrite;
# a download that isn't a real PDF (an unshared file returns a sign-in
# page) is deleted so it can't linger. Runs once per R session. Called
# explicitly by senators.qmd and the senator/lobby page generators.
sync_intake_profiles <- function() {
  if (!"profiles" %in% INTAKE_LIVE) return(invisible())
  if (isTRUE(getOption("legsim.profiles_synced"))) return(invisible())
  j <- read_intake_json("profiles")
  if (!is.null(j) && length(j$profiles) > 0) {
    p <- as.data.frame(j$profiles)
    for (i in seq_len(nrow(p))) {
      dir <- file.path(PROFILE_DIR, basename(p$role[i]))
      if (!dir.exists(dir)) dir.create(dir, recursive = TRUE)
      dest <- file.path(dir, basename(p$name[i]))
      tryCatch({
        curl::curl_download(
          paste0("https://drive.google.com/uc?export=download&id=", p$id[i]),
          dest, quiet = TRUE
        )
        first4 <- tryCatch(readBin(dest, "raw", n = 4), error = function(e) raw(0))
        if (!identical(first4, charToRaw("%PDF"))) {
          unlink(dest)
          message("WARNING: profile ", p$name[i],
                  " is not shared (got a sign-in page); skipped.")
        }
      },
      error = function(e) message("WARNING: could not fetch profile ",
                                  p$name[i], ": ", conditionMessage(e)))
    }
  }
  options(legsim.profiles_synced = TRUE)
  invisible()
}

# Committee agendas filed through the 2026 forms, from the gateway's
# agendas view into AGENDAS_DIR. Downloads always overwrite: a revision
# replaces its meeting's PDF under the same canonical name. A download
# that isn't a real PDF (unshared file -> sign-in page) is deleted so a
# broken copy can't stick. Runs once per R session; called explicitly by
# the pages that list agendas (agendas.qmd, index.qmd, committees.qmd).
sync_intake_agendas <- function() {
  if (!"agendas" %in% INTAKE_LIVE) return(invisible())
  if (isTRUE(getOption("legsim.agendas_synced"))) return(invisible())
  j <- read_intake_json("agendas")
  if (!is.null(j) && length(j$agendas) > 0) {
    a <- as.data.frame(j$agendas)
    if (!dir.exists(AGENDAS_DIR)) dir.create(AGENDAS_DIR, recursive = TRUE)
    for (i in seq_len(nrow(a))) {
      dest <- file.path(AGENDAS_DIR, basename(a$name[i]))
      tryCatch({
        curl::curl_download(
          paste0("https://drive.google.com/uc?export=download&id=", a$id[i]),
          dest, quiet = TRUE
        )
        first4 <- tryCatch(readBin(dest, "raw", n = 4), error = function(e) raw(0))
        if (!identical(first4, charToRaw("%PDF"))) {
          unlink(dest)
          message("WARNING: agenda ", a$name[i],
                  " is not shared (got a sign-in page); skipped.")
        }
      },
      error = function(e) message("WARNING: could not fetch agenda ",
                                  a$name[i], ": ", conditionMessage(e)))
    }
  }
  options(legsim.agendas_synced = TRUE)
  invisible()
}

# Scan the letters folder once (after syncing any letters filed through
# the intake form). Returns one row per letter with the org's full name
# joined in from the lobby list (empty data frame if none).
scan_letters <- function() {
  sync_intake_letters()
  token_pattern <- paste(names(LETTER_POSITIONS), collapse = "|")
  files <- list.files(LETTERS_DIR,
                      pattern = paste0("^[A-Za-z]+_SB[0-9]+_(", token_pattern, ")\\.pdf$"))
  if (length(files) == 0) return(data.frame())

  lobbys <- read.csv(LOBBY_CSV) |> mutate(Code = toupper(Code))

  data.frame(filename = files) |>
    mutate(
      org_code    = toupper(gsub("^([A-Za-z]+)_.*$", "\\1", filename)),
      bill_number = as.integer(gsub("^[A-Za-z]+_SB([0-9]+)_.*$", "\\1", filename)),
      token       = gsub("^.*_([a-z]+)\\.pdf$", "\\1", filename),
      position    = unname(LETTER_POSITIONS[token])
    ) |>
    select(-token) |>
    left_join(lobbys |> select(Code, Lobby, any_of("Color")), by = c("org_code" = "Code")) |>
    mutate(Lobby = ifelse(is.na(Lobby), org_code, Lobby)) |>
    # Filing date for letters that came through the form (NA for the
    # fixture files, which carry no date)
    left_join(letter_dates(), by = "filename")
}

# filename -> filed (Date) for the letters filed through the form
letter_dates <- function() {
  intake <- load_intake_letters()
  if (nrow(intake) > 0) intake |> select(filename, filed) |> distinct(filename, .keep_all = TRUE)
  else data.frame(filename = character(0), filed = as.Date(character(0)))
}

# Letters newest first (undated fixture letters sort last, by bill number)
arrange_letters <- function(letters) {
  letters |> arrange(desc(coalesce(filed, as.Date("1900-01-01"))), desc(bill_number))
}

# The Letters Desk feed (Lobbyists page): one entry per letter with the
# org's color chip, position, bill, subject, date and a link to the PDF.
# rel = "../" from a generated page. Build-time, like everything else.
letters_feed_html <- function(letters, bills, rel = "", limit = NA) {
  if (nrow(letters) == 0) return('<p class="wire-empty">No position letters filed yet.</p>')
  d <- letters |>
    left_join(bills |> select(bill_number, title, url_slug), by = "bill_number") |>
    arrange_letters()
  if (!is.na(limit)) d <- head(d, limit)
  color <- if ("Color" %in% names(d)) ifelse(is.na(d$Color) | d$Color == "", "#17345a", d$Color) else rep("#17345a", nrow(d))
  bill_link <- ifelse(is.na(d$url_slug), sprintf("SB-%d", d$bill_number),
                      sprintf('<a href="%s%s/%s.html">SB-%d</a>', rel, BILL_PAGES_DIR, d$url_slug, d$bill_number))
  subject <- ifelse(is.na(d$title) | d$title == "", "",
                    sprintf('<div class="letter-subject">%s</div>', d$title))
  when <- ifelse(is.na(d$filed), "", sprintf('<span class="letter-date">%s</span>', format(d$filed, "%b %d")))
  items <- sprintf(paste0(
    '<div class="letter-item">',
    '<div class="letter-meta"><span class="org-chip" style="--org-color:%s">%s</span>',
    '<a class="letter-org" href="%s%s/%s.html">%s</a>%s</div>',
    '<div class="letter-line"><b>%s</b> on %s</div>%s',
    '<a class="wire-more" href="%s%s/%s">Read the letter &rarr;</a></div>'),
    color, d$org_code, rel, LOBBY_PAGES_DIR, d$org_code, d$Lobby, when,
    d$position, bill_link, subject, rel, LETTERS_DIR, d$filename)
  paste(items, collapse = "\n")
}

# Status dot color class for a bill status (bills table, senator pages)
status_dot_class <- function(status) {
  ifelse(status == "Passed Senate", "s-pass",
         ifelse(startsWith(status, "Failed"), "s-fail", "s-active"))
}

# --- Lobbyist contributions -------------------------------------------------

# Read one lobby's contribution CSV (files/csvs/lobbyist_contributions/
# XXX_contributions.csv). The Total column holds the lobby's overall budget
# in its first row only. Returns list(rows = <clean data frame>, total = <number>).
# Cleaning is deliberately forgiving: last year's files mixed date formats,
# dollar signs, and decimal districts.
read_contribution_file <- function(path) {
  raw <- read.csv(path)

  total <- suppressWarnings(as.numeric(gsub("[$,]", "", as.character(raw$Total))))
  total <- total[!is.na(total)][1]

  rows <- raw |>
    select(-Total) |>
    mutate(
      Date = lubridate::mdy(Date),
      Recipient.District = suppressWarnings(
        as.integer(round(as.numeric(gsub("[$,]", "", as.character(Recipient.District)))))
      ),
      Contribution = suppressWarnings(as.numeric(gsub("[$,]", "", as.character(Contribution))))
    )

  list(rows = rows, total = total)
}

# All lobbies' contributions in one tidy frame: Date, Recipient.Name,
# Recipient.District, Contribution, Lobby_Code, Lobby. Rows with no usable
# district are kept (some recipients may not be senators). Combines the
# 2025 fixture files with rows filed through the 2026 Spending form.
load_all_contributions <- function() {
  files <- list.files(CONTRIB_DIR, pattern = "_contributions\\.csv$", full.names = TRUE)

  fixture_rows <- data.frame()
  if (length(files) > 0) {
    lobbys <- read.csv(LOBBY_CSV) |> mutate(Code = toupper(Code))
    fixture_rows <- map_df(files, function(f) {
      read_contribution_file(f)$rows |>
        mutate(Lobby_Code = toupper(gsub("_contributions\\.csv$", "", basename(f))))
    }) |>
      left_join(lobbys |> select(Code, Lobby), by = c("Lobby_Code" = "Code")) |>
      # A file whose code isn't in lobbyist_list.csv still displays as its
      # code instead of a literal "NA" on senator pages.
      mutate(Lobby = coalesce(Lobby, Lobby_Code))
  }

  intake <- load_intake_contributions()
  if (nrow(fixture_rows) == 0 && nrow(intake) == 0) return(empty_contributions())
  if (nrow(fixture_rows) == 0) return(intake)
  if (nrow(intake) == 0) return(fixture_rows)
  bind_rows(fixture_rows, intake)
}

# The typed zero-row contributions frame: no fixtures and nothing filed
# yet (the true start of a session). Filters and joins on Lobby_Code etc.
# work instead of erroring on a column-less data.frame.
empty_contributions <- function() {
  data.frame(
    Date = as.Date(character()), Recipient.Name = character(),
    Recipient.District = integer(), Contribution = numeric(),
    Lobby_Code = character(), Lobby = character()
  )
}

# ---------------------------------------------------------------------------
# Journalists' stories: a headline, an optional subhead, a PDF, and an
# optional cover image per piece, filed through the "Publish a Story"
# form. sync_intake_stories() downloads the files from the gateway's
# stories view into files/stories/<outlet slug>/ (canonical names, so a
# re-download overwrites); load_intake_stories() returns one row per
# story, newest first, with site-relative paths. story_card_html() draws
# a story the same way on the outlet pages and the News page.
# ---------------------------------------------------------------------------

# Download one shared Drive file. magic = the bytes a real file starts
# with ("%PDF"); NULL means "any file that isn't an HTML sign-in page".
fetch_drive_file <- function(id, dest, magic = "%PDF") {
  ok <- tryCatch({
    curl::curl_download(
      paste0("https://drive.google.com/uc?export=download&id=", id), dest, quiet = TRUE)
    head <- tryCatch(readBin(dest, "raw", n = 4), error = function(e) raw(0))
    if (is.null(magic)) length(head) > 0 && head[1] != charToRaw("<")
    else identical(head, charToRaw(magic))
  }, error = function(e) FALSE)
  if (!ok && file.exists(dest)) unlink(dest)
  ok
}

sync_intake_stories <- function() {
  if (!"stories" %in% INTAKE_LIVE) return(invisible())
  if (isTRUE(getOption("legsim.stories_synced"))) return(invisible())
  j <- read_intake_json("stories")
  if (!is.null(j) && length(j$stories) > 0) {
    s <- as.data.frame(j$stories)
    for (i in seq_len(nrow(s))) {
      dir <- file.path(STORIES_DIR, outlet_slug(s$outlet[i]))
      if (!dir.exists(dir)) dir.create(dir, recursive = TRUE)
      pdf_name <- if (nzchar(s$pdfName[i])) s$pdfName[i] else paste0(s$pdf[i], ".pdf")
      if (!fetch_drive_file(s$pdf[i], file.path(dir, basename(pdf_name))))
        message("WARNING: story PDF ", pdf_name, " could not be fetched; skipped.")
      if (nzchar(s$image[i]) && nzchar(s$imageName[i]))
        fetch_drive_file(s$image[i], file.path(dir, basename(s$imageName[i])), NULL)
    }
  }
  options(legsim.stories_synced = TRUE)
  invisible()
}

load_intake_stories <- function() {
  empty <- data.frame(time = as.POSIXct(character()), outlet = character(),
                      headline = character(), dek = character(),
                      pdf = character(), image = character(),
                      stringsAsFactors = FALSE)
  if (!"stories" %in% INTAKE_LIVE) return(empty)
  j <- read_intake_json("stories")
  if (is.null(j) || length(j$stories) == 0) return(empty)
  s <- as.data.frame(j$stories)
  slug <- outlet_slug(s$outlet)
  pdf_name <- ifelse(nzchar(s$pdfName), s$pdfName, paste0(s$pdf, ".pdf"))
  out <- data.frame(
    time     = as.POSIXct(s$time, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC"),
    outlet   = s$outlet,
    headline = s$headline,
    dek      = s$dek,
    pdf      = file.path(STORIES_DIR, slug, basename(pdf_name)),
    image    = ifelse(nzchar(s$image) & nzchar(s$imageName),
                      file.path(STORIES_DIR, slug, basename(s$imageName)), NA_character_),
    stringsAsFactors = FALSE
  )
  out <- out[file.exists(out$pdf), , drop = FALSE]      # only what synced
  out$image[!is.na(out$image) & !file.exists(out$image)] <- NA
  out[order(out$time, decreasing = TRUE), , drop = FALSE]
}

# Pixel size of a PNG or JPEG from its header (no image packages needed);
# c(NA, NA) for anything else.
image_size <- function(path) {
  be <- function(x) sum(as.numeric(x) * 256^(rev(seq_along(x)) - 1))
  b <- tryCatch(readBin(path, "raw", n = 65536), error = function(e) raw(0))
  if (length(b) >= 24 && identical(b[1:4], as.raw(c(0x89, 0x50, 0x4E, 0x47))))
    return(c(w = be(b[17:20]), h = be(b[21:24])))
  if (length(b) >= 4 && identical(b[1:2], as.raw(c(0xFF, 0xD8)))) {
    i <- 3
    while (i + 9 <= length(b)) {
      if (b[i] != as.raw(0xFF)) { i <- i + 1; next }
      m <- as.integer(b[i + 1])
      if (m == 0xFF) { i <- i + 1; next }
      if (m == 0x01 || (m >= 0xD0 && m <= 0xD9)) { i <- i + 2; next }
      if (m %in% c(0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF))
        return(c(w = be(b[(i + 7):(i + 8)]), h = be(b[(i + 5):(i + 6)])))
      i <- i + 2 + be(b[(i + 2):(i + 3)])
    }
  }
  c(w = NA_real_, h = NA_real_)
}

# One story as HTML. lead = the big treatment (wide image frame, large
# headline). show_outlet puts the paper's name in the kicker (the News
# page); the outlet's own page shows only the date. rel prefixes file
# paths for pages in subfolders ("../" on the outlet pages). An image
# narrower than 600px is not used: it would be blown up blurry inside
# the frame, so the card falls back to the typographic nameplate.
story_card_html <- function(st, lead = FALSE, show_outlet = FALSE, rel = "") {
  esc  <- htmltools::htmlEscape
  pdf  <- paste0(rel, st$pdf)
  when <- format(as.POSIXct(st$time, tz = "America/Los_Angeles"), "%B %d, %Y")
  when <- sub(" 0", " ", when, fixed = TRUE)
  # On the News page the outlet name links to the outlet's own page
  kicker <- if (show_outlet) {
    paste(sprintf('<a href="%s">%s</a>', outlet_url(st$outlet, rel), esc(st$outlet)), "\u00b7", when)
  } else when

  use_image <- !is.na(st$image)
  if (use_image) {
    w <- image_size(st$image)[["w"]]
    use_image <- is.na(w) || w >= 600
  }
  art <- if (use_image) {
    sprintf('<a class="story-art" href="%s" target="_blank" rel="noopener"><img src="%s" alt=""></a>',
            pdf, paste0(rel, st$image))
  } else {
    sprintf('<a class="story-art story-type" href="%s" target="_blank" rel="noopener"><span>%s</span></a>',
            pdf, esc(st$outlet))
  }
  dek <- if (!is.na(st$dek) && nzchar(st$dek)) sprintf('<p class="story-dek">%s</p>', esc(st$dek)) else ""

  paste0(
    '<article class="story', if (lead) ' story-lead' else '', '">', art,
    '<div class="story-body">',
    '<div class="story-kicker">', kicker, '</div>',
    '<h3 class="story-headline"><a href="', pdf, '" target="_blank" rel="noopener">',
    esc(st$headline), '</a></h3>', dek,
    '<a class="story-read" href="', pdf, '" target="_blank" rel="noopener">Read the story &rarr;</a>',
    '</div></article>'
  )
}

# The stories section for one outlet (or any set of stories): newest as
# the lead, the rest in a grid; a quiet line when there are none.
stories_html <- function(stories, rel = "", show_outlet = FALSE, limit = NA) {
  if (nrow(stories) == 0) return('<p class="stories-empty"><em>No stories published yet.</em></p>')
  if (!is.na(limit)) stories <- head(stories, limit)
  lead <- story_card_html(stories[1, ], lead = TRUE, show_outlet = show_outlet, rel = rel)
  rest <- if (nrow(stories) > 1) {
    cards <- vapply(seq_len(nrow(stories))[-1], function(i)
      story_card_html(stories[i, ], show_outlet = show_outlet, rel = rel), character(1))
    paste0('<div class="story-grid">', paste(cards, collapse = ""), '</div>')
  } else ""
  paste0(lead, rest)
}

# ---------------------------------------------------------------------------
# Campaign finance. Each lobbying organization has one PAC budget for the
# session, set by its tier (the Spending Power column of lobbyist_list.csv)
# and may give at most CONTRIBUTION_LIMIT to any one senator; each senator
# has a fundraising goal (the Goal column of senator_list.csv). The intake
# script (intake/apps-script/finance.gs) enforces the rules at submission
# with the SAME numbers — change them in both places together.
# Senators may also transfer money they hold to one another (the Transfer
# form; intake/apps-script/transfers.gs refuses anything over the sender's
# balance). Transfers move money between coffers and never change the
# lobby-side totals; a goal is judged on the BALANCE at session's end.
# ---------------------------------------------------------------------------

CONTRIBUTION_LIMIT <- 15000   # classroom number; must match finance.gs
TIER_BUDGETS <- c(High = 225000, Medium = 125000, Low = 75000)

# One row per organization: Code, Lobby, Tier, Budget
load_budgets <- function() {
  read.csv(LOBBY_CSV) |>
    mutate(Code = toupper(Code),
           Tier = ifelse(is.na(Spending.Power) | Spending.Power == "", NA, Spending.Power),
           Budget = unname(TIER_BUDGETS[Tier])) |>
    select(Code, Lobby, Tier, Budget)
}

# Each organization's budget, what it has given, and what is left
org_finance <- function(contribs = load_all_contributions()) {
  spent <- if (nrow(contribs) > 0) {
    contribs |> group_by(Code = toupper(Lobby_Code)) |>
      summarize(Spent = sum(Contribution, na.rm = TRUE), Gifts = n(), .groups = "drop")
  } else data.frame(Code = character(), Spent = numeric(), Gifts = integer())
  load_budgets() |>
    left_join(spent, by = "Code") |>
    mutate(Spent = coalesce(Spent, 0), Gifts = coalesce(Gifts, 0L),
           Remaining = Budget - Spent,
           Pct = ifelse(is.na(Budget) | Budget == 0, NA, pmin(100, 100 * Spent / Budget)))
}

# Each senator's goal and where they stand. Raised = lobby money received;
# TransfersIn / TransfersOut = money moved between senators; Balance =
# Raised + TransfersIn - TransfersOut is what the goal is judged on, so
# Pct (every progress bar on the site) uses Balance.
senator_finance <- function(senators = load_senators(), contribs = load_all_contributions(),
                            transfers = load_intake_transfers()) {
  raised <- if (nrow(contribs) > 0) {
    contribs |> filter(!is.na(Recipient.District)) |>
      group_by(District = as.integer(Recipient.District)) |>
      summarize(Raised = sum(Contribution, na.rm = TRUE), Donors = n_distinct(Lobby_Code), .groups = "drop")
  } else data.frame(District = integer(), Raised = numeric(), Donors = integer())
  t_in  <- transfers |> group_by(District = To.District) |>
    summarize(TransfersIn = sum(Amount), .groups = "drop")
  t_out <- transfers |> group_by(District = From.District) |>
    summarize(TransfersOut = sum(Amount), .groups = "drop")
  senators |>
    select(District, Name, Last.Name, Party, any_of(c("Goal", "Race"))) |>
    left_join(raised, by = "District") |>
    left_join(t_in,   by = "District") |>
    left_join(t_out,  by = "District") |>
    mutate(Raised = coalesce(Raised, 0), Donors = coalesce(Donors, 0L),
           TransfersIn  = coalesce(TransfersIn, 0),
           TransfersOut = coalesce(TransfersOut, 0),
           Balance = Raised + TransfersIn - TransfersOut,
           Goal = if ("Goal" %in% names(senators)) as.numeric(Goal) else NA_real_,
           Pct = ifelse(is.na(Goal) | Goal == 0, NA, 100 * Balance / Goal))
}

# "Last (D-16)" for a district, as the site names transfer parties
senator_tag <- function(district, senators) {
  if (length(district) == 0) return(character(0))
  s <- senators[match(district, senators$District), ]
  as.character(ifelse(is.na(s$Last.Name), paste("District", district),
         sprintf("%s (%s-%d)", s$Last.Name, s$Party, as.integer(district))))
}

# One senator's money as a bank statement: every lobby gift and every
# transfer in or out, newest first, with the running balance after each.
# Columns: Date, Type (Lobby gift / Transfer in / Transfer out), Who,
# Link (the other party's page, relative to `rel`), Amount (signed —
# transfers out are negative), Balance.
senator_ledger <- function(district, senators, contribs = load_all_contributions(),
                           transfers = load_intake_transfers(), rel = "../") {
  d <- as.integer(district)
  gifts <- if (nrow(contribs) > 0) {
    contribs |>
      filter(!is.na(Recipient.District), as.integer(Recipient.District) == d) |>
      transmute(Date, Type = "Lobby gift", Who = Lobby,
                Link = as.character(lobby_url(Lobby_Code, rel)), Amount = Contribution)
  } else data.frame()
  ins <- transfers |> filter(To.District == d) |>
    transmute(Date, Type = "Transfer in", Who = senator_tag(From.District, senators),
              Link = as.character(senator_url(From.District, rel)), Amount = Amount)
  outs <- transfers |> filter(From.District == d) |>
    transmute(Date, Type = "Transfer out", Who = senator_tag(To.District, senators),
              Link = as.character(senator_url(To.District, rel)), Amount = -Amount)
  rows <- bind_rows(gifts, ins, outs)
  if (nrow(rows) == 0) {
    return(data.frame(Date = as.Date(character()), Type = character(), Who = character(),
                      Link = character(), Amount = numeric(), Balance = numeric()))
  }
  rows |>
    arrange(Date) |>
    mutate(Balance = cumsum(Amount)) |>
    arrange(desc(Date), desc(row_number())) |>
    as.data.frame()
}

# A thin progress bar as HTML (for tables and stat blocks). pct may exceed
# 100 (over goal); the fill caps at full and the label shows the real number.
# One stat block for a .stat-strip (label, big value, optional sub line,
# optional extra HTML such as a progress bar)
stat_html <- function(label, value, sub = "", extra = "") {
  sprintf('<div class="stat"><span class="stat-label">%s</span><span class="stat-value">%s</span>%s%s</div>',
          label, value,
          if (sub == "") "" else sprintf('<span class="stat-sub">%s</span>', sub),
          extra)
}

# Lines of HTML as a raw block for a generated .qmd, so Pandoc never
# parses them as markdown (bill titles can contain * and _)
raw_html <- function(...) c("```{=html}", c(...), "```")

progress_bar_html <- function(pct, label = NULL) {
  pct <- ifelse(is.na(pct), 0, pct)
  if (is.null(label)) label <- paste0(round(pct), "%")
  sprintf('<div class="goal-bar" title="%s"><span class="goal-fill%s" style="width:%s%%"></span><span class="goal-label">%s</span></div>',
          label, ifelse(pct >= 100, " goal-met", ""), round(pmin(100, pct)), label)
}
