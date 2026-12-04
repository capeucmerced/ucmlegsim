# scripts/build_data_snapshot.R — the FIRST pre-render step (_quarto.yml).
#
# Takes ONE snapshot of every live data source at the start of the build, so
# that every page — the generated pages baked right now by the make_*.R
# scripts AND the top-level pages that render up to half an hour later, each
# in its own R session — bakes the SAME data. Before this step existed, the
# shared cache expired mid-build: the Senators table could show fundraising
# bars that matched nothing on the senator pages, because the two were
# computed from different fetches (and a flaky gateway answer could hand a
# late page zero contributions altogether).
#
# How: wipe the per-build caches, then fetch each source once, with retries.
# read_intake_json() and read_sheet_safe() (scripts/shared.R) keep successful
# results on disk for hours, so every later R session in this build reads
# these snapshot files instead of the network.
#
# If a source stays unreachable the build STOPS on purpose: a failed build
# leaves the last good site deployed, which beats publishing pages that are
# each missing a different slice of data.
#
# Rendering offline (plane, outage)? Keep the snapshot you already have:
#   LEGSIM_OFFLINE=1 quarto render

source("scripts/shared.R")

if (Sys.getenv("LEGSIM_OFFLINE") == "1") {
  message("LEGSIM_OFFLINE=1 — keeping the existing data snapshot")
} else {
  unlink(INTAKE_CACHE_DIR, recursive = TRUE)
  unlink(SHEET_CACHE_DIR,  recursive = TRUE)

  # Each source is fetched once, with retries inside. This step stops at
  # the FIRST source it cannot read: the build fails either way, and
  # waiting on the rest (each can take minutes to time out) only holds up
  # the next build.
  failed <- NULL

  # The intake gateway, one fetch per live view
  for (view in INTAKE_LIVE) {
    if (is.null(read_intake_json(view))) {
      failed <- paste0("intake view \"", view, "\" (", FETCH_FAIL_REASON[[view]], ")")
      break
    }
  }

  # The five vote tabs. A successful read always has columns (the header
  # row), even before any votes exist — zero columns means the fetch failed.
  if (is.null(failed)) for (code in names(VOTE_SHEET_URLS)) {
    ok <- FALSE
    for (attempt in 1:3) {
      if (ncol(read_sheet_safe(VOTE_SHEET_URLS[[code]])) > 0) { ok <- TRUE; break }
      if (attempt < 3) Sys.sleep(2 * attempt)
    }
    if (!ok) {
      failed <- paste0("vote sheet \"", code, "\" (",
                       FETCH_FAIL_REASON[[VOTE_SHEET_URLS[[code]]]], ")")
      break
    }
  }

  if (!is.null(failed)) {
    # What broke goes on the FIRST line: that line is what GitHub shows on
    # the failed run's page, so nobody has to open a log to learn it.
    # (Error text from the network can span lines: fold it onto one.)
    failed <- gsub("\\s+", " ", failed)
    stop("Could not read ", failed, " — stopping the build rather than ",
         "publishing pages with missing data. The last good site stays up.",
         "\n(Rendering offline on purpose? LEGSIM_OFFLINE=1 quarto render)")
  }
  message("Data snapshot complete: ", length(INTAKE_LIVE), " intake views + ",
          length(VOTE_SHEET_URLS), " vote sheets")
}
