/**
 * bills_assembler.gs — turns a "File a Bill" submission into a formatted
 * bill PDF, with automatic SB numbering and amendment versioning.
 *
 * *** DRAFT: written before the course account existed. Must be walked
 * *** through live at deploy (see intake/README.md step 7) before students
 * *** use it. The logic is complete; Drive/Docs quirks may need touch-ups.
 *
 * Flow on submission (called from intake_workbook.gs):
 *   new bill    -> assign next SB number -> assemble PDF -> email author
 *   amendment   -> archive current PDF as _vN -> assemble replacement ->
 *                  email author
 *
 * The bill template is a Google Doc with these placeholders:
 *   {{SB}} {{AUTHOR}} {{TITLE}} {{DIGEST}} {{FLAGS}} {{BODY}}
 * The student's legal text lives in their pre-provisioned body doc
 * (Roster columns "Bill Doc 1"/"Bill Doc 2"), written with normal Docs
 * formatting including italics/strikethrough.
 */

// Both settings live in Script Properties (see intake_workbook.gs), so
// re-pasting this file never loses them; these are only fallbacks.
var BILL_TEMPLATE_DOC_ID = 'PUT-TEMPLATE-DOC-ID-HERE-AT-DEPLOY';

// New bills are numbered above this floor. BETA (2025 fixtures still on
// the site, occupying SB-1..75): 75. At the real launch: 0.
var SB_NUMBER_FLOOR = 0;

function handleBillSubmit(e) {
  var row = rowAsObject(e);
  var who = rosterLookup(row['Email Address']);
  if (!who || String(who['Role']).toLowerCase().trim() !== 'senator') {
    // Nearly always a student signed in to a different Google account
    // than the one they registered with. This used to return silently:
    // the row sat unnumbered and nobody was told (in Dec 2026 a senator
    // filed the same amendment three times that way and lost a day). So
    // the row is marked and the sender hears about it at once.
    console.error('Bill filed by non-senator account: ' + row['Email Address']);
    setScriptColumn_(e, 'Status', 'void: not a registered senator account');
    try {
      GmailApp.sendEmail(
        row['Email Address'],
        'Not filed: this Google account is not registered as a senator',
        'Your bill submission was NOT filed. It came from ' + row['Email Address'] +
        ', which is not registered as a senator in the simulation.\n\n' +
        'This almost always means the form was open under a different Google ' +
        'account than the one you registered with. Open the form again, check ' +
        'the account shown at the top of the form, switch to your registered ' +
        'account there, and submit once more.\n\n' +
        'Not sure which account is registered? It is the one your "LegSim — ' +
        'SB Draft" docs are shared with. Or submit "Check my role" (in the ' +
        'site\'s Filing Cabinet) from each account: it emails back what that ' +
        'account is registered as.'
      );
    } catch (mailErr) {
      console.error('Could not email the sender: ' + mailErr);
    }
    return;
  }

  var sheet = e.range.getSheet();
  var head = sheet.getRange(1, 1, 1, sheet.getLastColumn()).getValues()[0];
  var lastNameSlug = String(who['Last Name']).toUpperCase().replace(/ /g, '_');

  var isAmendment = valueByPrefix(row, 'Is this a new bill') === 'Amendment';
  var sbNumber;

  var templateId = deployProp('BILL_TEMPLATE_DOC_ID', BILL_TEMPLATE_DOC_ID);

  // The bill's metadata: what this row answers, otherwise pulled forward
  // from the bill's earlier rows. Amendment rows carry optional
  // "Updated …" overrides — blank means keep, so nothing gets wiped by
  // an amendment that only changes the text. (Old-layout rows carried
  // the plain columns instead; both work.)
  var upFlags = String(valueByPrefix(row, 'Updated flags') || '');
  var meta = {
    subject: String(valueByPrefix(row, 'Updated short subject') ||
                    valueByPrefix(row, 'Short subject') || ''),
    digest:  String(valueByPrefix(row, 'Updated digest') ||
                    valueByPrefix(row, 'Digest') || '')
  };
  meta.flags = upFlags ? withoutNoFlags(upFlags)
                       : String(valueByPrefix(row, 'Flags') || '');
  var flagsAnswered = upFlags !== '' || meta.flags !== '';

  if (isAmendment) {
    sbNumber = billNumberFrom(valueByPrefix(row, 'Which of your bills'));
    var prior = latestBillMeta(sheet, head, sbNumber, e.range.getRow());

    // A wrong pick bounces instead of touching someone else's bill —
    // the dropdown lists every filed bill, so this is the likely slip.
    if (!prior.found || (prior.email &&
        prior.email !== String(row['Email Address']).toLowerCase().trim())) {
      sheet.getRange(e.range.getRow(), head.indexOf('Status') + 1).setValue('void');
      GmailApp.sendEmail(
        row['Email Address'],
        'Not filed: SB-' + sbNumber + ' is not one of your bills',
        'Your amendment was not filed: SB-' + sbNumber + ' was not introduced ' +
        'from this account. Nothing was changed. Pick one of your own bills ' +
        'in the amendment dropdown and submit again.'
      );
      return;
    }

    if (!meta.subject)  meta.subject = prior.subject;
    if (!meta.digest)   meta.digest  = prior.digest;
    if (!flagsAnswered) meta.flags   = prior.flags;

    archiveCurrentVersion(lastNameSlug, sbNumber);
  } else {
    // Bills filed seconds apart run this handler at the same time.
    // Without the lock, both read the same "highest number so far" and
    // take the same SB (it happened at the 2026 deadline, burying a
    // bill). The lock covers only choosing the number and writing it.
    var lock = LockService.getScriptLock();
    lock.waitLock(120000);
    try {
      sbNumber = nextSbNumber(sheet, head);
      sheet.getRange(e.range.getRow(), head.indexOf('SB Number') + 1).setValue(sbNumber);
      SpreadsheetApp.flush();
    } finally {
      lock.releaseLock();
    }
  }

  // Record the assigned number on the row so the site and later
  // amendments can find it
  sheet.getRange(e.range.getRow(), head.indexOf('SB Number') + 1).setValue(sbNumber);

  // Which body doc: the form asks outright ("Draft 1" / "Draft 2") —
  // explicit beats inferring it from filing order.
  // "Draft A"/"Draft B" (accepts legacy "Draft 1"/"Draft 2"): A = Doc 1
  var draftChoice = String(valueByPrefix(row, 'Which of your two draft docs'));
  var docId = /[B2]/.test(draftChoice) ? who['Bill Doc 2'] : who['Bill Doc 1'];
  if (!docId) { console.error('No body doc on the roster for ' + row['Email Address']); return; }

  var pdf = assembleBillPdf({
    sb: sbNumber,
    author: who['First Name'] + ' ' + who['Last Name'] +
            ' (' + (who['Party'] || 'D') + '-' + who['District'] + ')',
    title: meta.subject,
    digest: meta.digest,
    flags: flagsLine(meta.flags),
    bodyDocId: docId,
    templateId: templateId,
    fileName: lastNameSlug + '_SB' + sbNumber + '.pdf'
  });

  GmailApp.sendEmail(
    row['Email Address'],
    'Filed: SB-' + sbNumber + ' — ' + meta.subject,
    'Your bill has been filed and will appear on the site shortly. ' +
    'The formatted text is attached — if anything looks wrong, fix your ' +
    'bill doc and submit an amendment.',
    { attachments: [pdf] }
  );

  // Every dropdown that lists filed bills learns the new one immediately —
  // and an amendment that changes the title refreshes its entry
  addBillToFormDropdowns(sbNumber, meta.subject);
}

/** Newest non-empty metadata (and owner email) across a bill's earlier
 *  non-void rows. Rows are in submission order; skipRow is the sheet row
 *  being handled right now. Applies the same override rules per row, so
 *  chains of amendments resolve correctly. */
function latestBillMeta(sheet, head, sbNumber, skipRow) {
  var vals    = sheet.getDataRange().getValues();
  var cSb     = head.indexOf('SB Number');
  var cStat   = head.indexOf('Status');
  var cMail   = colStartingWith(head, 'Email Address');
  var cSubj   = colStartingWith(head, 'Short subject');
  var cUpSubj = colStartingWith(head, 'Updated short subject');
  var cDig    = colStartingWith(head, 'Digest');
  var cUpDig  = colStartingWith(head, 'Updated digest');
  var cFlag   = colStartingWith(head, 'Flags');
  var cUpFlag = colStartingWith(head, 'Updated flags');

  var cell = function (r, c) { return c >= 0 ? String(vals[r][c] || '') : ''; };
  var meta = { found: false, email: '', subject: '', digest: '', flags: '' };
  for (var i = 1; i < vals.length; i++) {
    if (i === skipRow - 1) continue;               // the row being handled
    if (cell(i, cStat)) continue;                  // void rows are ignored
    if (parseInt(vals[i][cSb], 10) !== sbNumber) continue;
    meta.found = true;
    if (cell(i, cMail)) meta.email = cell(i, cMail).toLowerCase().trim();
    var s = cell(i, cUpSubj) || cell(i, cSubj); if (s) meta.subject = s;
    var d = cell(i, cUpDig)  || cell(i, cDig);  if (d) meta.digest  = d;
    if (cell(i, cUpFlag))      meta.flags = withoutNoFlags(cell(i, cUpFlag));
    else if (cell(i, cFlag))   meta.flags = cell(i, cFlag);
  }
  return meta;
}

/** Push "SB-n — Subject" into every dropdown that lists filed bills: the
 *  Bills form's amend picker and the Letters form's bill picker. Form ids
 *  come from Script Properties (stored by forms_builder's finish());
 *  forms built before that existed are skipped harmlessly. */
function addBillToFormDropdowns(sbNumber, subject) {
  [['Bills', 'Which of your bills'], ['Letters', 'Which bill']].forEach(function (t) {
    try {
      var fid = deployProp('FORM_ID_' + t[0], '');
      if (!fid) return;
      var items = FormApp.openById(fid).getItems(FormApp.ItemType.LIST);
      for (var i = 0; i < items.length; i++) {
        var li = items[i].asListItem();
        if (li.getTitle().indexOf(t[1]) !== 0) continue;
        var vals = li.getChoices().map(function (c) { return c.getValue(); })
          .filter(function (v) {
            return v.indexOf('(choices sync') !== 0 &&      // builder placeholder
                   v.indexOf('SB-' + sbNumber + ' ') !== 0; // re-added fresh below
          });
        vals.push('SB-' + sbNumber + ' — ' + subject);
        li.setChoiceValues(vals);
      }
    } catch (err) {
      console.error('Could not update the ' + t[0] + ' form dropdown: ' + err);
    }
  });
}

/** Highest assigned SB number so far (or the floor) + 1. */
function nextSbNumber(sheet, head) {
  var col = head.indexOf('SB Number');
  var max = parseInt(deployProp('SB_NUMBER_FLOOR', SB_NUMBER_FLOOR), 10) || 0;
  var vals = sheet.getDataRange().getValues();
  for (var i = 1; i < vals.length; i++) {
    var n = parseInt(vals[i][col], 10);
    if (!isNaN(n) && n > max) max = n;
  }
  return max + 1;
}

/** Copy the current PDF into previous_bills as the next _vN. */
function archiveCurrentVersion(lastNameSlug, sbNumber) {
  var bills = filesSubfolder('bills');
  var prev  = filesSubfolder('previous_bills');
  var name  = lastNameSlug + '_SB' + sbNumber + '.pdf';

  var existing = bills.getFilesByName(name);
  if (!existing.hasNext()) return; // nothing filed yet, nothing to archive
  var current = existing.next();

  var v = 1;
  while (prev.getFilesByName(lastNameSlug + '_SB' + sbNumber + '_v' + v + '.pdf').hasNext()) v++;
  var archived = current.makeCopy(lastNameSlug + '_SB' + sbNumber + '_v' + v + '.pdf', prev);
  try { archived.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW); } catch (e) {}
  current.setTrashed(true); // replaced by the newly assembled PDF
}

/** Flags checkbox join ("Appropriations/fiscal, 2/3rds vote") -> the
 *  digest's metadata line, as on a real bill: "Vote: 2/3rds.
 *  Appropriations/fiscal: yes. Local program: no." Matches by keyword,
 *  so rows filed under the older flag labels still read. */
function flagsLine(flagsAnswer) {
  var flags = String(flagsAnswer || '');
  var has = function (word) { return flags.indexOf(word) !== -1 ? 'yes' : 'no'; };
  return 'Vote: ' + (flags.indexOf('2/3') !== -1 ? '2/3rds' : 'Majority') +
         '. Appropriations/fiscal: ' + has('Appropriation') +
         '. Local program: ' + has('Local program') + '.';
}

/** The digest may run several paragraphs: each line of the answer
 *  becomes its own paragraph, styled like the template's {{DIGEST}}. */
function fillDigest(body, digest) {
  var parts = String(digest || '').split(/\s*\n\s*/)
    .filter(function (p) { return p !== ''; });
  if (parts.length === 0) parts = [''];
  var para = body.findText('{{DIGEST}}').getElement().getParent();
  var at = body.getChildIndex(para);
  var paras = [para];
  for (var k = 1; k < parts.length; k++) {
    paras.push(body.insertParagraph(at + k, para.copy()));
  }
  paras.forEach(function (p, i) { putLiteral(p, '{{DIGEST}}', parts[i]); });
  return paras;
}

/**
 * The look of everything above the legal text, set explicitly on every
 * bill (the template's own styling cascaded bold italic down the page,
 * so it can't be trusted): no italics anywhere above the legal text, a
 * plain-weight digest, bold flag names with plain values, and a rule
 * between the vote line and the enacting clause. Runs before the legal
 * text is imported, so the student's own formatting is never touched.
 */
function styleBillTop_(body, digestParas, flagsPara) {
  var marker = body.findText('{{BODY}}').getElement().getParent();
  for (var i = 0; i < body.getChildIndex(marker); i++) {
    var el = body.getChild(i);
    if (el.getType() !== DocumentApp.ElementType.PARAGRAPH) continue;
    var t = el.asParagraph().editAsText();
    if (t.getText().length) t.setItalic(false);
  }

  digestParas.forEach(function (p) {
    var t = p.editAsText();
    if (t.getText().length) t.setBold(false);
  });

  // The vote line is found through its placeholder's paragraph, never by
  // searching for "Vote:" (students have pasted vote lines into digests)
  var line = flagsPara.asParagraph().editAsText();
  var s = line.getText();
  if (s.length) {
    line.setBold(false);
    ['Vote:', 'Appropriations/fiscal:', 'Local program:'].forEach(function (label) {
      var at = s.indexOf(label);
      if (at !== -1) line.setBold(at, at + label.length - 1, true);
    });
  }
  body.insertParagraph(body.getChildIndex(flagsPara) + 1, '').appendHorizontalRule();
}

/** Swap every occurrence of a placeholder for text, keeping the
 *  placeholder's formatting. Unlike replaceText, the text is inserted
 *  literally: a "$" or "\" a student typed is never read as regex. */
function putLiteral(container, placeholder, text) {
  text = String(text || '');
  var hit;
  while ((hit = container.findText(placeholder))) {
    var t = hit.getElement().asText();
    var s = hit.getStartOffset(), e = hit.getEndOffsetInclusive();
    if (text) t.insertText(s, text);
    t.deleteText(s + text.length, e + text.length);
  }
}

/** Struck text -> red, italic text -> blue, from fromIndex to the end of
 *  the body (the region the student's legal text was imported into). */
function colorizeAmendmentMarks(body, fromIndex) {
  for (var i = fromIndex; i < body.getNumChildren(); i++) {
    var el = body.getChild(i);
    if (el.getType() !== DocumentApp.ElementType.PARAGRAPH &&
        el.getType() !== DocumentApp.ElementType.LIST_ITEM) continue;
    var t = el.asText();
    var txt = t.getText();
    if (!txt) continue;
    var idx = t.getTextAttributeIndices();
    for (var j = 0; j < idx.length; j++) {
      var start = idx[j];
      var end = (j + 1 < idx.length ? idx[j + 1] : txt.length) - 1;
      if (end < start) continue;
      if (t.isStrikethrough(start)) t.setForegroundColor(start, end, '#c00000');
      else if (t.isItalic(start))   t.setForegroundColor(start, end, '#1155cc');
    }
  }
}

/** Fill the template, append the body doc's content, export a named PDF. */
function assembleBillPdf(spec) {
  var working = DriveApp.getFileById(spec.templateId)
    .makeCopy('assembling-' + spec.fileName);
  var doc = DocumentApp.openById(working.getId());
  var body = doc.getBody();

  body.replaceText('{{SB}}', 'SB-' + spec.sb);
  body.replaceText('{{AUTHOR}}', spec.author);
  putLiteral(body, '{{TITLE}}', spec.title);
  var digestParas = fillDigest(body, spec.digest);
  var flagsPara = body.findText('{{FLAGS}}').getElement().getParent();
  body.replaceText('{{FLAGS}}', spec.flags);
  styleBillTop_(body, digestParas, flagsPara);

  // Replace the {{BODY}} placeholder paragraph with the student's legal
  // text, copied element by element so italics/strikethrough survive.
  var marker = body.findText('{{BODY}}').getElement().getParent();
  var markerIndex = body.getChildIndex(marker);
  var source = DocumentApp.openById(spec.bodyDocId).getBody();
  // A list's numbering style belongs to the list in its own document, so
  // a copied list item keeps its indent but loses its number or bullet.
  // Restore each item's glyph and nesting, and rejoin items that shared
  // a list so numbering continues (1, 2, 3) instead of restarting.
  // Docs' list presets such as "1) a) i)" are not in the API's glyph enum:
  // getGlyphType() returns null for them, and an item with no glyph
  // prints with no number at all. Those items get a glyph by nesting
  // level instead (1. / a. / i.); numbering still continues because the
  // items are rejoined to one list below.
  var LEVEL_GLYPHS = [DocumentApp.GlyphType.NUMBER, DocumentApp.GlyphType.LATIN_LOWER,
                      DocumentApp.GlyphType.ROMAN_LOWER];
  var listFor = {};   // source list id -> first item inserted for it
  for (var i = 0; i < source.getNumChildren(); i++) {
    var el = source.getChild(i).copy();
    var t = el.getType();
    if (t === DocumentApp.ElementType.PARAGRAPH) {
      body.insertParagraph(markerIndex + 1 + i, el);
    } else if (t === DocumentApp.ElementType.LIST_ITEM) {
      var src = source.getChild(i).asListItem();
      var item = body.insertListItem(markerIndex + 1 + i, el);
      var id = src.getListId();
      if (listFor[id]) item.setListId(listFor[id]); else listFor[id] = item;
      item.setNestingLevel(src.getNestingLevel());
      item.setGlyphType(src.getGlyphType() ||
                        LEVEL_GLYPHS[src.getNestingLevel() % LEVEL_GLYPHS.length]);
    } else if (t === DocumentApp.ElementType.TABLE) {
      body.insertTable(markerIndex + 1 + i, el);
    }
  }
  body.removeChild(marker);

  // leginfo-style amendment colors, applied to the imported legal text
  // only (the template's own italics stay black): struck = red,
  // italic (added language) = blue. Students never color by hand.
  colorizeAmendmentMarks(body, markerIndex);

  doc.saveAndClose();

  var pdf = working.getAs(MimeType.PDF).setName(spec.fileName);
  var bills = filesSubfolder('bills');
  // Replace any same-named PDF (amendment case)
  var dupes = bills.getFilesByName(spec.fileName);
  while (dupes.hasNext()) dupes.next().setTrashed(true);
  var created = bills.createFile(pdf);
  // Bill PDFs are public site documents; link-view lets the build fetch them
  try { created.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW); } catch (e) {}

  working.setTrashed(true); // the working Doc copy is no longer needed
  return pdf;
}

/**
 * Dry run: assembles a sample bill exactly as a filing would and emails
 * the PDF to you. The sample covers everything the assembler handles: a
 * multi-paragraph digest with a "$", 2/3rds + fiscal flags, and legal
 * text with a numbered list (one sub-point nested under it), a bulleted
 * list, added (italic) and removed (struck) language. (A real draft doc
 * using Docs' "1) a) i)" preset is the case the glyph fallback exists
 * for; the API can't build one here, so test that with a dummy filing.)
 * Touches no sheet
 * row, takes no SB number, and trashes its temporary files, so the site
 * never sees it. Run it after any change to the bill assembly.
 */
function testBillAssembly() {
  var G = DocumentApp.GlyphType;
  var sample = DocumentApp.create('LegSim dry run legal text (temporary)');
  var b = sample.getBody();
  b.appendParagraph('SECTION 1. The Legislature finds and declares all of the following:');
  var first = b.appendListItem('First finding, numbered 1.').setGlyphType(G.NUMBER);
  b.appendListItem('Second finding, numbered 2.').setListId(first).setGlyphType(G.NUMBER);
  b.appendListItem('A sub-point nested under 2, lettered a.')
    .setListId(first).setNestingLevel(1).setGlyphType(G.LATIN_LOWER);
  b.appendListItem('Third finding, numbered 3.').setListId(first).setGlyphType(G.NUMBER);
  b.appendParagraph('SEC. 2. The department shall consider:');
  var dot = b.appendListItem('a bulleted item').setGlyphType(G.BULLET);
  b.appendListItem('another bulleted item').setListId(dot).setGlyphType(G.BULLET);
  var amend = b.appendParagraph('SEC. 3. Existing law reads in black. ');
  var t = amend.editAsText();
  var s = t.getText().length;
  t.appendText('This added language prints blue. ');
  t.setItalic(s, t.getText().length - 1, true);
  var s2 = t.getText().length;
  t.appendText('This removed language prints red.');
  t.setItalic(s2, t.getText().length - 1, false);
  t.setStrikethrough(s2, t.getText().length - 1, true);
  sample.saveAndClose();

  var fileName = 'DRYRUN_SB0.pdf';
  try {
    var pdf = assembleBillPdf({
      sb: 0,
      author: 'Dry Run (D-0)',
      title: 'Dry Run Act',
      digest: 'Existing law establishes a sample program.\n' +
              'This bill would appropriate $7 million to expand it.',
      flags: flagsLine('Appropriations/fiscal, 2/3rds vote'),
      bodyDocId: sample.getId(),
      templateId: deployProp('BILL_TEMPLATE_DOC_ID', BILL_TEMPLATE_DOC_ID),
      fileName: fileName
    });
  } finally {
    DriveApp.getFileById(sample.getId()).setTrashed(true);
    var left = filesSubfolder('bills').getFilesByName(fileName);
    while (left.hasNext()) left.next().setTrashed(true);
  }

  MailApp.sendEmail(Session.getEffectiveUser().getEmail(),
    'LegSim dry run: sample bill assembly',
    'Check the attached PDF. Above the line: a plain digest in two ' +
    'paragraphs (the second with "$7 million"), then "Vote: 2/3rds. ' +
    'Appropriations/fiscal: yes. Local program: no." with only the names ' +
    'bold, and no italics. Below it: findings numbered 1, 2, 3 with a ' +
    'lettered sub-point under 2, two bulleted items, and a sentence ' +
    'whose added part is blue and removed part red.',
    { attachments: [pdf] });
  Logger.log('Dry run emailed to ' + Session.getEffectiveUser().getEmail());
}

/**
 * Admin: repairs new-bill rows that share an SB number (bills filed
 * within seconds of each other before the numbering lock existed). The
 * site shows only the LATER row of such a pair; the earlier one is
 * buried. This re-files each buried row under the next free number —
 * fresh PDF from the senator's draft doc as it is now, confirmation
 * email to the senator, dropdown entries — while the bill the site
 * already shows keeps its number. Does nothing if there are no
 * duplicates, so it is safe to run as a check.
 */
function repairDuplicateBillNumbers() {
  var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheetByName('Bills');
  var vals = sheet.getDataRange().getValues();
  var head = vals[0];
  var cSb   = head.indexOf('SB Number');
  var cStat = head.indexOf('Status');
  var cType = colStartingWith(head, 'Is this a new bill');
  var cMail = colStartingWith(head, 'Email Address');
  var slugOf = function (sheetRow) {
    var who = rosterLookup(vals[sheetRow - 1][cMail]);
    return who ? String(who['Last Name']).toUpperCase().replace(/ /g, '_') : '';
  };

  var rowsBySb = {};                     // SB number -> its new-bill rows, in order
  for (var i = 1; i < vals.length; i++) {
    if (cStat >= 0 && vals[i][cStat]) continue;            // void rows
    if (String(vals[i][cType]) === 'Amendment') continue;  // amendments share numbers by design
    var sb = parseInt(vals[i][cSb], 10);
    if (isNaN(sb)) continue;
    (rowsBySb[sb] = rowsBySb[sb] || []).push(i + 1);
  }

  var log = [];
  Object.keys(rowsBySb).forEach(function (sb) {
    var rows = rowsBySb[sb];
    if (rows.length < 2) return;
    var keptSlug = slugOf(rows[rows.length - 1]);
    rows.slice(0, -1).forEach(function (sheetRow) {
      // The buried bill's PDF carries the duplicated number: retire it
      // (unless it shares a filename with the bill being kept).
      var slug = slugOf(sheetRow);
      if (slug && slug !== keptSlug) {
        var old = filesSubfolder('bills').getFilesByName(slug + '_SB' + sb + '.pdf');
        while (old.hasNext()) old.next().setTrashed(true);
      }
      sheet.getRange(sheetRow, cSb + 1).clearContent();
      SpreadsheetApp.flush();
      handleBillSubmit({ range: sheet.getRange(sheetRow, 1) });
      SpreadsheetApp.flush();
      var now = sheet.getRange(sheetRow, cSb + 1).getValue();
      log.push('row ' + sheetRow + ' (' + vals[sheetRow - 1][cMail] + '): was SB-' + sb +
               (now ? ', now SB-' + now : ', NOT re-filed — check the Roster for this account'));
    });
  });

  Logger.log(log.length ? 'Re-filed:\n' + log.join('\n') : 'No duplicate bill numbers.');
  if (log.length) requestSiteRebuild();
}

// --- Bills that were submitted but never filed ------------------------------
// A row with no SB Number and no Status means the handler never ran
// (Google failed the trigger), failed partway (the admin was emailed a
// "handler error on Bills"), or, before Dec 2026, came from an account
// that is not a registered senator (that case is now marked void and
// the sender is told). listUnnumberedBills() reports each such row and
// why; refileUnnumberedBills() files the new bills that can be filed.
// An amendment that was never processed is resubmitted by the senator.

/** Why a Bills row cannot be filed right now ('' when it can). */
function billRowProblem_(rowObj) {
  var who = rosterLookup(rowObj['Email Address']);
  if (!who) return 'this account is not on the Roster';
  if (String(who['Role']).toLowerCase().trim() !== 'senator') {
    return 'this account\'s Roster Role is "' + who['Role'] + '", not senator';
  }
  var draft = String(valueByPrefix(rowObj, 'Which of your two draft docs'));
  if (!(/[B2]/.test(draft) ? who['Bill Doc 2'] : who['Bill Doc 1'])) {
    return 'no draft doc on the Roster for this senator (run provisionBillDocs)';
  }
  return '';
}

/** The Bills rows that have no SB Number and no Status. */
function unnumberedBillRows_() {
  var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheetByName('Bills');
  var vals = sheet.getDataRange().getValues();
  var head = vals[0];
  var cSb = head.indexOf('SB Number'), cStat = head.indexOf('Status');
  var cTime = colStartingWith(head, 'Timestamp');
  var out = [];
  for (var i = 1; i < vals.length; i++) {
    if (vals[i][cSb] !== '' && vals[i][cSb] !== null) continue;
    if (cStat >= 0 && vals[i][cStat]) continue;
    var row = {};
    for (var j = 0; j < head.length; j++) row[head[j]] = vals[i][j];
    var when = vals[i][cTime] instanceof Date
      ? Utilities.formatDate(vals[i][cTime], Session.getScriptTimeZone(), 'MMM d h:mm a')
      : String(vals[i][cTime]);
    out.push({
      sheetRow: i + 1, row: row, when: when,
      isNew: String(valueByPrefix(row, 'Is this a new bill')) !== 'Amendment',
      subject: String(valueByPrefix(row, 'Short subject') || ''),
      problem: billRowProblem_(row)
    });
  }
  return { sheet: sheet, rows: out };
}

/** Admin, read-only: lists every submitted-but-unfiled bill and why. */
function listUnnumberedBills() {
  var found = unnumberedBillRows_().rows;
  if (!found.length) { Logger.log('Every Bills row has an SB Number or a Status.'); return; }
  Logger.log(found.map(function (r) {
    return 'row ' + r.sheetRow + ' | ' + r.when + ' | ' + r.row['Email Address'] + ' | ' +
           (r.isNew ? 'New bill' : 'Amendment') + ' | ' + r.subject + '\n    -> ' +
           (!r.isNew ? 'amendment that was never processed: have the senator resubmit it'
            : r.problem ? 'CANNOT FILE: ' + r.problem
            : 'ready: refileUnnumberedBills() will file it');
  }).join('\n'));
}

/** Admin: files every unnumbered new-bill row that can be filed, as if
 *  it had just been submitted (next SB number, PDF from the draft doc as
 *  it is now, confirmation email, dropdown entries). Run
 *  listUnnumberedBills() first to see what it will do. */
function refileUnnumberedBills() {
  var found = unnumberedBillRows_();
  var cSb = found.sheet.getRange(1, 1, 1, found.sheet.getLastColumn()).getValues()[0]
    .indexOf('SB Number');
  var log = [];
  found.rows.forEach(function (r) {
    if (!r.isNew || r.problem) return;
    handleBillSubmit({ range: found.sheet.getRange(r.sheetRow, 1) });
    SpreadsheetApp.flush();
    var n = found.sheet.getRange(r.sheetRow, cSb + 1).getValue();
    log.push('row ' + r.sheetRow + ' (' + r.row['Email Address'] + '): ' +
             (n ? 'filed as SB-' + n : 'still not filed'));
  });
  Logger.log(log.length ? log.join('\n') : 'Nothing to file.');
  if (log.length) requestSiteRebuild();
}

// --- Rebuilding published bills ------------------------------------------------
// After a change to how bills are assembled (Oct 2026: list numbering),
// rebuildBillPdfs() regenerates every current bill's PDF in place: the
// number, author, title, digest and flags as filed, and the legal text
// from the draft doc the latest filing used. No new Previous Text
// version, no email to anyone. A bill is SKIPPED when its draft doc was
// edited after that bill was last filed: the doc may now hold unfiled
// changes, and publishing them would be wrong. Runs in batches under
// Google's 6-minute limit: rerun until the log says it is finished.

var REBUILD_PROGRESS_KEY = 'REBUILD_PROGRESS';

function rebuildBillPdfs() {
  var started = Date.now();
  var props = PropertiesService.getScriptProperties();
  var progress = JSON.parse(props.getProperty(REBUILD_PROGRESS_KEY) || '{}');

  var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheetByName('Bills');
  var vals = sheet.getDataRange().getValues();
  var head = vals[0];
  var cSb = head.indexOf('SB Number'), cStat = head.indexOf('Status');
  var cTime = colStartingWith(head, 'Timestamp');
  var cDraft = colStartingWith(head, 'Which of your two draft docs');

  var latest = {};                         // SB -> its newest non-void row
  for (var i = 1; i < vals.length; i++) {
    if (cStat >= 0 && vals[i][cStat]) continue;
    var sb = parseInt(vals[i][cSb], 10);
    if (!isNaN(sb)) latest[sb] = i;
  }
  var all = Object.keys(latest).map(Number).sort(function (a, b) { return a - b; });
  var templateId = deployProp('BILL_TEMPLATE_DOC_ID', BILL_TEMPLATE_DOC_ID);
  var rebuiltNow = 0;

  for (var k = 0; k < all.length; k++) {
    var n = all[k];
    if (progress[n]) continue;
    if (Date.now() - started > 4.5 * 60 * 1000) break;   // leave room to save

    try {
      var r = latest[n];
      var meta = latestBillMeta(sheet, head, n, -1);
      var who = rosterLookup(meta.email);
      if (!who) { progress[n] = 'skipped: author not on the Roster'; continue; }
      var docId = /[B2]/.test(String(vals[r][cDraft])) ? who['Bill Doc 2'] : who['Bill Doc 1'];
      if (!docId) { progress[n] = 'skipped: no draft doc on the Roster'; continue; }

      var filed = new Date(vals[r][cTime]);
      var edited = DriveApp.getFileById(docId).getLastUpdated();
      if (edited.getTime() > filed.getTime() + 60 * 1000) {
        var hasList = DocumentApp.openById(docId).getBody()
          .getListItems().length > 0;
        progress[n] = 'skipped: draft doc edited after filing' +
          (hasList ? ' (USES LISTS: needs an amendment to fix numbering)' : '');
        continue;
      }

      var slug = String(who['Last Name']).toUpperCase().replace(/ /g, '_');
      assembleBillPdf({
        sb: n,
        author: who['First Name'] + ' ' + who['Last Name'] +
                ' (' + (who['Party'] || 'D') + '-' + who['District'] + ')',
        title: meta.subject,
        digest: meta.digest,
        flags: flagsLine(meta.flags),
        bodyDocId: docId,
        templateId: templateId,
        fileName: slug + '_SB' + n + '.pdf'
      });
      progress[n] = 'rebuilt';
      rebuiltNow++;
    } catch (err) {
      progress[n] = 'FAILED: ' + err.message;
    }
  }

  var remaining = all.filter(function (n) { return !progress[n]; }).length;
  if (remaining > 0) {
    props.setProperty(REBUILD_PROGRESS_KEY, JSON.stringify(progress));
    Logger.log('Rebuilt ' + rebuiltNow + ' this run; ' + remaining +
               ' bill(s) left. Run rebuildBillPdfs again.');
  } else {
    props.deleteProperty(REBUILD_PROGRESS_KEY);
    var lines = all.map(function (n) { return 'SB-' + n + ': ' + progress[n]; });
    var notRebuilt = lines.filter(function (l) { return !/: rebuilt$/.test(l); });
    Logger.log('FINISHED. ' + (all.length - notRebuilt.length) + ' of ' + all.length +
               ' bills rebuilt.' + (notRebuilt.length ? '\nNot rebuilt:\n' + notRebuilt.join('\n') : ''));
  }
  if (rebuiltNow > 0) requestSiteRebuild();
}

/**
 * Admin: rebuilds every dropdown that lists filed bills — the Bills
 * form's amend picker, the Letters form's bill picker, and the vote
 * sheets' Bill list — from the bills now on file: one entry per SB
 * number, newest title, void rows ignored. Run it after voiding a bill,
 * or whenever a picker shows a stale title.
 */
function syncBillDropdowns() {
  var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheetByName('Bills');
  var vals = sheet.getDataRange().getValues();
  var head = vals[0];
  var cSb = head.indexOf('SB Number'), cStat = head.indexOf('Status');
  var nums = {};
  for (var i = 1; i < vals.length; i++) {
    if (cStat >= 0 && vals[i][cStat]) continue;
    var n = parseInt(vals[i][cSb], 10);
    if (!isNaN(n)) nums[n] = true;
  }
  var choices = Object.keys(nums).map(Number).sort(function (a, b) { return a - b; })
    .map(function (n) { return 'SB-' + n + ' — ' + latestBillMeta(sheet, head, n, -1).subject; });

  [['Bills', 'Which of your bills'], ['Letters', 'Which bill']].forEach(function (t) {
    var fid = deployProp('FORM_ID_' + t[0], '');
    if (!fid) return;
    FormApp.openById(fid).getItems(FormApp.ItemType.LIST).forEach(function (it) {
      var li = it.asListItem();
      if (li.getTitle().indexOf(t[1]) === 0) {
        li.setChoiceValues(choices.length ? choices : [PLACEHOLDER]);
      }
    });
  });
  var voteCount = syncVoteBillList();
  Logger.log('Form pickers rebuilt with ' + choices.length + ' bill(s); vote-sheet list: ' +
             voteCount + ' bill(s).');
}
