/**
 * newsfeed_api.gs — serves newsfeed posts as JSON, fresh within seconds.
 *
 * The website's feed pages fetch this endpoint in the reader's browser, so
 * new posts appear on refresh without any site rebuild.
 *
 * Install: in the "LegSim Intake" workbook's Apps Script project.
 * Deploy (one time): Deploy → New deployment → Web app →
 *   Execute as: Me · Who has access: Anyone → copy the /exec URL into
 *   the site's feed JavaScript.
 * After editing this file, use Deploy → Manage deployments → edit →
 * New version (the URL stays the same).
 *
 * PRIVACY: student emails exist in the Posts tab but are joined to the
 * Roster here and never leave this script — the JSON contains display
 * fields only.
 */

/**
 * This web app is the ONLY way intake data leaves Google — the site never
 * uses publish-to-web on intake tabs, because every response tab carries
 * the submitter's email. Each view joins the Roster server-side and emits
 * de-identified fields only, so this URL is safe to sit in public code.
 *
 *   .../exec                 -> the newsfeed (posts view, default)
 *   .../exec?view=spending   -> contributions: date, district, recipient,
 *                               amount, org — never the email
 *   .../exec?view=letters    -> position letters: date, org, bill,
 *                               position, Drive file id — never the email
 */
function doGet(e) {
  var view = (e && e.parameter && e.parameter.view) || 'posts';

  // Serve from a 30-second cache: a classroom of simultaneous page loads
  // becomes one spreadsheet read, and warm responses return much faster.
  var cache = CacheService.getScriptCache();
  var hit = cache.get('json-' + view);
  if (hit) {
    return ContentService.createTextOutput(hit)
      .setMimeType(ContentService.MimeType.JSON);
  }

  var json = view === 'spending'    ? buildSpendingJson()
           : view === 'transfers'   ? buildTransfersJson()
           : view === 'letters'     ? buildLettersJson()
           : view === 'bills'       ? buildBillsJson()
           : view === 'profiles'    ? buildProfilesJson()
           : view === 'editions'    ? buildEditionsJson()
           : view === 'stories'     ? buildStoriesJson()
           : view === 'agendas'     ? buildAgendasJson()
           : view === 'assignments' ? buildAssignmentsJson()
           : view === 'referrals'   ? buildReferralsJson()
           : view === 'forms'       ? buildFormsJson()
           : buildPostsJson();

  // (The cache refuses anything over 100 KB. The bills view outgrew that
  // in fall 2026, so it is rebuilt on every request: only the site build
  // asks for it, so that is fine.)
  try { cache.put('json-' + view, json, 30); } catch (err) {}
  return ContentService.createTextOutput(json)
    .setMimeType(ContentService.MimeType.JSON);
}

/** email -> org code, from the Roster tab */
function rosterOrgMap() {
  var rosterRows = SpreadsheetApp.getActiveSpreadsheet()
    .getSheetByName('Roster').getDataRange().getValues();
  var rHead = rosterRows[0];
  var orgByEmail = {};
  for (var i = 1; i < rosterRows.length; i++) {
    var email = String(rosterRows[i][rHead.indexOf('Email')]).toLowerCase().trim();
    var org   = String(rosterRows[i][rHead.indexOf('Org Code')] || '').toUpperCase().trim();
    if (email && org) orgByEmail[email] = org;
  }
  return orgByEmail;
}

/** Filed bills: one entry per SB number. Per FIELD, the latest non-empty
 *  value across the bill's non-void rows wins: an amendment row only
 *  carries the "Updated …" fields the student filled in, and inherits
 *  everything it left blank (the "None —" choices clear flags/secondary
 *  topic explicitly). Author identity comes from the Roster; emails
 *  never leave. */
function buildBillsJson() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();

  // email -> senator identity
  var senByEmail = {};
  var rosterRows = ss.getSheetByName('Roster').getDataRange().getValues();
  var rHead = rosterRows[0];
  for (var i = 1; i < rosterRows.length; i++) {
    var em = String(rosterRows[i][rHead.indexOf('Email')]).toLowerCase().trim();
    if (em && String(rosterRows[i][rHead.indexOf('Role')]).toLowerCase().trim() === 'senator') {
      senByEmail[em] = {
        first:    rosterRows[i][rHead.indexOf('First Name')],
        last:     rosterRows[i][rHead.indexOf('Last Name')],
        district: rosterRows[i][rHead.indexOf('District')],
        party:    rosterRows[i][rHead.indexOf('Party')] || 'D'
      };
    }
  }

  var bySb = {};
  var sheet = ss.getSheetByName('Bills');
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues();
    var head = rows[0];
    var cTime   = needCol_(head, 'Timestamp', 'Bills');
    var cMail   = needCol_(head, 'Email Address', 'Bills');
    var cSubj   = colStartingWith(head, 'Short subject');
    var cDig    = colStartingWith(head, 'Digest');
    var cFlags  = colStartingWith(head, 'Flags');
    var cTopic  = colStartingWith(head, 'Primary Topic');
    var cTop2   = colStartingWith(head, 'Secondary Topic');
    var cUpSubj = colStartingWith(head, 'Updated short subject');
    var cUpDig  = colStartingWith(head, 'Updated digest');
    var cUpFlag = colStartingWith(head, 'Updated flags');
    var cUpTop  = colStartingWith(head, 'Updated primary topic');
    var cUpTop2 = colStartingWith(head, 'Updated secondary topic');
    var cSb     = head.indexOf('SB Number');
    if (cSb === -1) {
      throw new Error('The "Bills" tab has no "SB Number" column. Its header row ' +
                      '(row 1) was probably edited: restore that header and this view works again.');
    }
    var cStat   = head.indexOf('Status');

    for (var j = 1; j < rows.length; j++) {
      var r = rows[j];
      if (!isoTime_(r[cTime])) continue;   // hand-typed row with no valid timestamp: not a filing
      if (cStat >= 0 && r[cStat]) continue;          // void rows are ignored
      var sb = parseInt(r[cSb], 10);
      if (isNaN(sb)) continue;                       // never got a number
      var who = senByEmail[String(r[cMail]).toLowerCase().trim()];
      if (!who) continue;

      var cellv = function (c) { return c >= 0 ? String(r[c] || '') : ''; };
      var earlier = bySb[sb] || { subject: '', digest: '', flags: '', topic: '', topic2: '' };

      var flags = cellv(cUpFlag) ? withoutNoFlags(cellv(cUpFlag))
                : cellv(cFlags) || earlier.flags;
      var topic2 = cellv(cUpTop2) === NO_TOPIC2_CHOICE ? ''
                 : cellv(cUpTop2) || cellv(cTop2) || earlier.topic2;

      var entry = {
        time:     isoTime_(r[cTime]),
        sb:       sb,
        subject:  cellv(cUpSubj) || cellv(cSubj) || earlier.subject,
        digest:   cellv(cUpDig)  || cellv(cDig)  || earlier.digest,
        flags:    flags,
        topic:    cellv(cUpTop)  || cellv(cTopic) || earlier.topic,
        topic2:   topic2,
        first:    String(who.first),
        last:     String(who.last),
        district: parseInt(who.district, 10),
        party:    String(who.party),
        fileId:   ''
      };

      // rows are in submission order, so later rows overwrite earlier
      bySb[sb] = entry;
    }
  }

  var out = Object.keys(bySb).map(function (k) { return bySb[k]; });

  // Each bill's current PDF (bills/SLUG_SBn.pdf): one Drive search per
  // BILL, made below. It used to be made in the loop above, once per ROW,
  // with every result but each bill's last thrown away: by December 2026
  // that was about 300 searches, and this view took over a minute.
  var billsFolder = out.length ? filesSubfolder('bills') : null;

  // Archived pre-amendment versions (previous_bills/SLUG_SBn_vN.pdf, created
  // by archiveCurrentVersion): matched back to their bill so the site can
  // build each page's Previous Text tab. One folder scan covers all bills.
  var entryByName = {};
  out.forEach(function (b) {
    var name = String(b.last).toUpperCase().replace(/ /g, '_') + '_SB' + b.sb;
    var pdfs = billsFolder.getFilesByName(name + '.pdf');
    if (pdfs.hasNext()) b.fileId = pdfs.next().getId();
    b.prev = [];
    entryByName[name] = b;
  });
  var prevFiles = filesSubfolder('previous_bills').getFiles();
  while (prevFiles.hasNext()) {
    var pf = prevFiles.next();
    var m = pf.getName().match(/^(.+_SB\d+)_v(\d+)\.pdf$/);
    if (m && entryByName[m[1]]) {
      entryByName[m[1]].prev.push({ v: parseInt(m[2], 10), id: pf.getId() });
    }
  }

  return JSON.stringify({ bills: out });
}

/** Current committee assignments: each question's newest answer (currentAssignments), reduced to
 *  district numbers (parsed from the "SD-2 · Tester, New (D)" labels —
 *  districts are the stable key; names never leave in this view).
 *  Empty object when nothing has been submitted yet. */
function buildAssignmentsJson() {
  var current = currentAssignments();    // merged across submissions
  if (!current) return JSON.stringify({ assignments: null });
  var head = current.head;
  var last = current.row;

  var one = function (prefix) {           // first SD-number in a cell
    var c = headIndexByPrefix(head, prefix);
    if (c < 0) return null;
    var m = String(last[c] || '').match(/SD-(\d+)/);
    return m ? parseInt(m[1], 10) : null;
  };
  var many = function (prefix) {          // every SD-number in a cell —
    var c = headIndexByPrefix(head, prefix);   // labels contain commas, so
    if (c < 0) return [];                      // never split on them
    var out = [], re = /SD-(\d+)/g, s = String(last[c] || ''), m;
    while ((m = re.exec(s)) !== null) out.push(parseInt(m[1], 10));
    return out;
  };

  var committees = ['LGL', 'ANR', 'BLH', 'APP'].map(function (up) {
    return {
      code:    up.toLowerCase(),
      chair:   one(up + ' Chair'),
      vice:    one(up + ' Vice Chair'),
      members: many(up + ' Members')
    };
  });

  return JSON.stringify({ assignments: {
    time: isoTime_(last[headIndexByPrefix(head, 'Timestamp')]),
    committees: committees,
    leadership: {
      protem:   one('Pro Tem'),
      majority: one('Majority Leader'),
      minority: one('Minority Leader'),
      majwhip:  one('Majority Whip'),
      minwhip:  one('Minority Whip'),
      mindep:   one('Minority Deputy Whip')
    }
  }});
}

/** Bill referrals: every row in order, later referrals of the same bill
 *  overriding earlier ones. Emits one {sb, committee} pair per bill. */
function buildReferralsJson() {
  var bySb = {};
  var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheetByName('Referrals');
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues();
    var head = rows[0];
    for (var j = 1; j < rows.length; j++) {
      ['LGL', 'ANR', 'BLH'].forEach(function (up) {
        var c = headIndexByPrefix(head, up + ' referrals');
        if (c < 0) return;
        String(rows[j][c] || '').split(/\r?\n/).forEach(function (line) {
          var no = billNumberFrom(line);
          if (no !== null) bySb[no] = up.toLowerCase();
        });
      });
    }
  }
  var out = Object.keys(bySb).map(function (k) {
    return { sb: parseInt(k, 10), committee: bySb[k] };
  });
  return JSON.stringify({ referrals: out });
}

/** Every form's public URL, from the FORM_ID_* properties the builder
 *  stores — so the site's form links maintain themselves across years. */
function buildFormsJson() {
  var out = {};
  var props = PropertiesService.getScriptProperties().getProperties();
  Object.keys(props).forEach(function (k) {
    if (k.indexOf('FORM_ID_') !== 0) return;
    try {
      out[k.slice('FORM_ID_'.length)] = FormApp.openById(props[k]).getPublishedUrl();
    } catch (e) {}
  });
  return JSON.stringify({ forms: out });
}

/** Current committee agendas: the canonical-named PDFs in agendas/
 *  (code_MM_DD_YY.pdf). Superseded revisions (_prevN) stay in Drive as
 *  the paper trail and are not served. Filenames only — no emails. */
function buildAgendasJson() {
  var out = [];
  var files = filesSubfolder('agendas').getFiles();
  while (files.hasNext()) {
    var f = files.next();
    if (!/^[a-z]+_\d{2}_\d{2}_\d{2}\.pdf$/i.test(f.getName())) continue;
    out.push({ name: f.getName(), id: f.getId() });
  }
  return JSON.stringify({ agendas: out });
}

/** Newspaper editions, in submission order: name, link, submission time,
 *  and the outlet joined from the Roster — never the email. */
function buildEditionsJson() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();

  var outletByEmail = {};
  var rosterRows = ss.getSheetByName('Roster').getDataRange().getValues();
  var rHead = rosterRows[0];
  for (var i = 1; i < rosterRows.length; i++) {
    var em = String(rosterRows[i][rHead.indexOf('Email')]).toLowerCase().trim();
    var outlet = String(rosterRows[i][rHead.indexOf('Outlet')] || '').trim();
    if (em && outlet) outletByEmail[em] = outlet;
  }

  var out = [];
  var sheet = ss.getSheetByName('Editions');
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues();
    var head = rows[0];
    var cTime = needCol_(head, 'Timestamp', 'Editions');
    var cMail = needCol_(head, 'Email Address', 'Editions');
    var cEd   = needCol_(head, 'Edition name', 'Editions');
    var cLink = needCol_(head, 'Link to the edition', 'Editions');
    for (var j = 1; j < rows.length; j++) {
      var r = rows[j];
      if (!isoTime_(r[cTime])) continue;   // hand-typed row with no valid timestamp: not a filing
      if (!r[cEd] && !r[cLink]) continue;
      out.push({
        time:    isoTime_(r[cTime]),
        edition: String(r[cEd] || ''),
        link:    String(r[cLink] || ''),
        outlet:  outletByEmail[String(r[cMail]).toLowerCase().trim()] || ''
      });
    }
  }
  return JSON.stringify({ editions: out });
}

/** Role-profile PDFs, straight from the role_profiles/ folder tree:
 *  role subfolder + canonical filename + id, nothing else (the filenames
 *  are script-made and carry no emails). The build downloads by id. */
function buildProfilesJson() {
  var out = [];
  var parent = filesSubfolder('role_profiles');
  ['senators', 'lobbyists', 'journalists'].forEach(function (sub) {
    var it = parent.getFoldersByName(sub);
    if (!it.hasNext()) return;
    var files = it.next().getFiles();
    while (files.hasNext()) {
      var f = files.next();
      if (!/_profile\.pdf$/i.test(f.getName())) continue;
      out.push({ role: sub, name: f.getName(), id: f.getId() });
    }
  });
  return JSON.stringify({ profiles: out });
}

/** Current position letters; the build downloads the PDFs by file id. */
function buildLettersJson() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var orgByEmail = rosterOrgMap();

  var out = [];
  var sheet = ss.getSheetByName('Letters');
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues();
    var head = rows[0];
    var cTime   = needCol_(head, 'Timestamp', 'Letters');
    var cMail   = needCol_(head, 'Email Address', 'Letters');
    var cBill   = needCol_(head, 'Which bill', 'Letters');
    var cPos    = needCol_(head, 'Position', 'Letters');
    var cStatus = colStartingWith(head, 'Status');

    for (var j = 1; j < rows.length; j++) {
      var r = rows[j];
      if (!isoTime_(r[cTime])) continue;   // hand-typed row with no valid timestamp: not a filing
      if (cStatus >= 0 && r[cStatus]) continue; // superseded/void rows stay private history
      var who = orgByEmail[String(r[cMail]).toLowerCase().trim()];
      if (!who || !r[cBill]) continue;
      // The upload is found by VALUE (the one cell holding a Drive link),
      // never by its column title — titles are whatever the form said
      var idMatch = null;
      for (var c = 0; c < r.length; c++) {
        var v = String(r[c] || '');
        if (/https:\/\/(drive|docs)\.google\.com\//.test(v)) {
          idMatch = v.match(/[-\w]{25,}/);
          if (idMatch) break;
        }
      }
      var billMatch = String(r[cBill]).match(/(\d+)/);
      if (!billMatch || !idMatch) continue;
      out.push({
        time:     isoTime_(r[cTime]),
        org:      who,
        bill:     parseInt(billMatch[1], 10),
        position: String(r[cPos]),
        fileId:   idMatch[0]
      });
    }
  }
  return JSON.stringify({ letters: out });
}

/** Contributions with the org resolved from the Roster; emails stripped. */
function buildSpendingJson() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var orgByEmail = rosterOrgMap();

  var out = [];
  var sheet = ss.getSheetByName('Spending');
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues();
    var head = rows[0];
    var cTime  = needCol_(head, 'Timestamp', 'Spending');
    var cMail  = needCol_(head, 'Email Address', 'Spending');
    var cRecip = needCol_(head, 'Who received', 'Spending');
    var cAmt   = needCol_(head, 'Amount', 'Spending');
    var cStat  = head.indexOf('Status');   // refused contributions are voided

    for (var j = 1; j < rows.length; j++) {
      var r = rows[j];
      if (!isoTime_(r[cTime])) continue;   // hand-typed row with no valid timestamp: not a filing
      if (cStat >= 0 && r[cStat]) continue;
      var who = orgByEmail[String(r[cMail]).toLowerCase().trim()];
      if (!who || !r[cRecip]) continue; // no org registered -> not a contribution
      // Recipient format: "SD-16 · Hurtado, Melissa (D)"
      var recip = String(r[cRecip]);
      var dm = recip.match(/^SD-(\d+)/);
      out.push({
        time:      isoTime_(r[cTime]),
        org:       who,
        district:  dm ? parseInt(dm[1], 10) : null,
        recipient: recip.replace(/^SD-\d+\s*·\s*/, '').replace(/\s*\([DR]\)\s*$/, ''),
        amount:    Number(r[cAmt])
      });
    }
  }
  return JSON.stringify({ contributions: out });
}

/** ?view=transfers — senator-to-senator transfers: time, from, to (both
 *  districts), amount. Voided (refused) rows are left out. Districts
 *  only: no names or emails leave Google. */
function buildTransfersJson() {
  var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheetByName('Transfers');
  var out = [];
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues(), head = rows[0];
    var cTime  = needCol_(head, 'Timestamp', 'Transfers');
    var cMail  = needCol_(head, 'Email Address', 'Transfers');
    var cRecip = needCol_(head, 'Who receives', 'Transfers');
    var cAmt   = needCol_(head, 'Amount', 'Transfers');
    var cStat  = head.indexOf('Status');
    var districtByEmail = senatorDistrictMap_();   // transfers.gs
    for (var j = 1; j < rows.length; j++) {
      var r = rows[j];
      if (!isoTime_(r[cTime])) continue;   // hand-typed row with no valid timestamp: not a filing
      if (cStat >= 0 && r[cStat]) continue;
      var from = districtByEmail[String(r[cMail]).toLowerCase().trim()];
      var dm = String(r[cRecip] || '').match(/^SD-(\d+)/);
      if (!from || !dm) continue;
      out.push({
        time:   isoTime_(r[cTime]),
        from:   parseInt(from, 10),
        to:     parseInt(dm[1], 10),
        amount: Number(r[cAmt])
      });
    }
  }
  return JSON.stringify({ transfers: out });
}

/** Column lookup by prefix — response columns carry full question titles. */
/** ISO time for a Timestamp cell, or null when the cell holds no valid
 *  date. A form always writes one; a row typed or edited by hand may
 *  not. Every view skips such rows instead of dying: one blank cell once
 *  took down ?view=bills, and with it every site build (Dec 2026). */
function isoTime_(v) {
  var d = new Date(v);
  return isNaN(d.getTime()) ? null : d.toISOString();
}

/** Index of the column whose header starts with `prefix`, for a column
 *  the view cannot work without. If the tab has no such header the view
 *  FAILS with a message that says which tab and which column, instead
 *  of returning an empty list: an empty list is valid JSON, so the site
 *  would publish it and a whole section would silently vanish. (Dec
 *  2026: the Bills tab's "Timestamp" header was overtyped with "mai".)
 *  A failing view stops the site build, which keeps the last good site. */
function needCol_(head, prefix, tab) {
  var c = colStartingWith(head, prefix);
  if (c === -1) {
    throw new Error('The "' + tab + '" tab has no column starting with "' + prefix +
                    '". Its header row (row 1) was probably edited: restore that ' +
                    'header and this view works again.');
  }
  return c;
}

function colStartingWith(head, prefix) {
  for (var i = 0; i < head.length; i++) {
    if (String(head[i]).toLowerCase().indexOf(prefix.toLowerCase()) === 0) return i;
  }
  return -1;
}

function buildPostsJson() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();

  // email -> {name, outlet, handle} from the Roster tab
  var roster = {};
  var rosterRows = ss.getSheetByName('Roster').getDataRange().getValues();
  var rHead = rosterRows[0];
  for (var i = 1; i < rosterRows.length; i++) {
    var row = rosterRows[i];
    var email = String(row[rHead.indexOf('Email')]).toLowerCase().trim();
    if (email) {
      roster[email] = {
        name:   row[rHead.indexOf('First Name')] + ' ' + row[rHead.indexOf('Last Name')],
        outlet: row[rHead.indexOf('Outlet')]
      };
    }
  }

  var posts = [];
  var sheet = ss.getSheetByName('Posts');
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues();
    var head = rows[0];
    var cTime = needCol_(head, 'Timestamp', 'Posts');
    var cMail = needCol_(head, 'Email Address', 'Posts');
    var cHead = needCol_(head, 'Headline', 'Posts');
    var cDesc = colStartingWith(head, 'Description');
    var cLink = colStartingWith(head, 'Link');

    for (var j = 1; j < rows.length; j++) {
      var r = rows[j];
      if (!isoTime_(r[cTime])) continue;   // hand-typed row with no valid timestamp: not a filing
      var who = roster[String(r[cMail]).toLowerCase().trim()];
      if (!who || !r[cHead]) continue;  // unregistered account or empty row -> skip
      posts.push({
        time:     isoTime_(r[cTime]),
        // A roster row with no First/Last name falls back to the outlet
        name:     String(who.name || '').trim() || who.outlet || 'Staff',
        outlet:   who.outlet || '',
        headline: String(r[cHead]),
        dek:      cDesc >= 0 ? String(r[cDesc] || '') : '',
        link:     cLink >= 0 ? String(r[cLink] || '') : ''
      });
    }
  }

  // Newest first, capped so the payload stays small
  posts.sort(function (a, b) { return a.time < b.time ? 1 : -1; });
  posts = posts.slice(0, 200);

  return JSON.stringify({ posts: posts });
}

/** Journalists' stories: headline, subhead, outlet (from the Roster),
 *  time, and the Drive ids of the PDF and optional cover image — the
 *  names the handler gave them, never the email. Rows with a Status
 *  (voided) or no filed PDF are skipped. */
function buildStoriesJson() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();

  var outletByEmail = {};
  var rosterRows = ss.getSheetByName('Roster').getDataRange().getValues();
  var rHead = rosterRows[0];
  for (var i = 1; i < rosterRows.length; i++) {
    var em = String(rosterRows[i][rHead.indexOf('Email')]).toLowerCase().trim();
    var outlet = String(rosterRows[i][rHead.indexOf('Outlet')] || '').trim();
    if (em && outlet) outletByEmail[em] = outlet;
  }

  var out = [];
  var sheet = ss.getSheetByName('Stories');
  if (sheet && sheet.getLastRow() > 1) {
    var rows = sheet.getDataRange().getValues();
    var head = rows[0];
    var cTime = needCol_(head, 'Timestamp', 'Stories');
    var cMail = needCol_(head, 'Email Address', 'Stories');
    var cHead = needCol_(head, 'Headline', 'Stories');
    var cDek  = colStartingWith(head, 'Subhead');
    var cPdf  = head.indexOf('Story File');
    var cImg  = head.indexOf('Image File');
    var cStat = head.indexOf('Status');
    for (var j = 1; j < rows.length; j++) {
      var r = rows[j];
      if (!isoTime_(r[cTime])) continue;   // hand-typed row with no valid timestamp: not a filing
      if (cStat >= 0 && r[cStat]) continue;
      if (cPdf < 0 || !r[cPdf]) continue;
      var who = outletByEmail[String(r[cMail]).toLowerCase().trim()];
      if (!who) continue;
      var entry = {
        time:     isoTime_(r[cTime]),
        outlet:   who,
        headline: String(r[cHead] || ''),
        dek:      cDek >= 0 ? String(r[cDek] || '') : '',
        pdf:      String(r[cPdf]),
        pdfName:  '',
        image:    cImg >= 0 ? String(r[cImg] || '') : '',
        imageName: ''
      };
      try { entry.pdfName = DriveApp.getFileById(entry.pdf).getName(); } catch (err) {}
      if (entry.image) {
        try { entry.imageName = DriveApp.getFileById(entry.image).getName(); }
        catch (err) { entry.image = ''; }
      }
      out.push(entry);
    }
  }
  return JSON.stringify({ stories: out });
}
