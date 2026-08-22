.pragma library

// YouVersion publishes a day-of-year Verse of the Day calendar as USFM refs.
// Unofficial community endpoint (reference list only — not verse text).
var YOUVERSION_VOTD_URL = "https://nodejs.bible.com/api/moments/votd/3.1"

var VERSIONS = ["ESV", "NIV", "KJV"]
var DEFAULT_VERSION = "ESV"

// Hard caps so a hostile/huge response or on-disk file cannot balloon the shell.
var MAX_YOUVERSION_BYTES = 65536   // calendar JSON (~18KB today)
var MAX_MIDVASH_BYTES = 16384      // single passage payload
var MAX_CACHE_BYTES = 8192
var MAX_PREFS_BYTES = 512
var MAX_VERSE_CHARS = 4000
var MAX_REFERENCE_CHARS = 120


// Common USFM book ids → English names (Protestant canon)
var USFM_BOOKS = {
  "GEN": "Genesis", "EXO": "Exodus", "LEV": "Leviticus", "NUM": "Numbers", "DEU": "Deuteronomy",
  "JOS": "Joshua", "JDG": "Judges", "RUT": "Ruth", "1SA": "1 Samuel", "2SA": "2 Samuel",
  "1KI": "1 Kings", "2KI": "2 Kings", "1CH": "1 Chronicles", "2CH": "2 Chronicles",
  "EZR": "Ezra", "NEH": "Nehemiah", "EST": "Esther", "JOB": "Job", "PSA": "Psalm", "PS": "Psalm",
  "PRO": "Proverbs", "ECC": "Ecclesiastes", "SNG": "Song of Solomon", "ISA": "Isaiah",
  "JER": "Jeremiah", "LAM": "Lamentations", "EZK": "Ezekiel", "DAN": "Daniel",
  "HOS": "Hosea", "JOL": "Joel", "AMO": "Amos", "OBA": "Obadiah", "JON": "Jonah",
  "MIC": "Micah", "NAM": "Nahum", "HAB": "Habakkuk", "ZEP": "Zephaniah", "HAG": "Haggai",
  "ZEC": "Zechariah", "MAL": "Malachi",
  "MAT": "Matthew", "MRK": "Mark", "LUK": "Luke", "JHN": "John",
  "ACT": "Acts", "ROM": "Romans", "1CO": "1 Corinthians", "2CO": "2 Corinthians",
  "GAL": "Galatians", "EPH": "Ephesians", "PHP": "Philippians", "COL": "Colossians",
  "1TH": "1 Thessalonians", "2TH": "2 Thessalonians", "1TI": "1 Timothy", "2TI": "2 Timothy",
  "TIT": "Titus", "PHM": "Philemon", "HEB": "Hebrews", "JAS": "James",
  "1PE": "1 Peter", "2PE": "2 Peter", "1JN": "1 John", "2JN": "2 John", "3JN": "3 John",
  "JUD": "Jude", "REV": "Revelation"
}

function todayKey(date) {
  var d = date || new Date()
  var y = d.getFullYear()
  var m = d.getMonth() + 1
  var day = d.getDate()
  return y + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day
}

function dayOfYear(date) {
  var d = date || new Date()
  var start = new Date(d.getFullYear(), 0, 0)
  var diff = d - start
  var oneDay = 1000 * 60 * 60 * 24
  return Math.floor(diff / oneDay)
}

function emptyVerse() {
  return { text: "", reference: "", version: "", date: "" }
}

function normalizeVersion(v) {
  var s = String(v || "").toUpperCase()
  for (var i = 0; i < VERSIONS.length; i++) {
    if (VERSIONS[i] === s) return s
  }
  return DEFAULT_VERSION
}

function nextVersion(current) {
  var cur = normalizeVersion(current)
  var idx = 0
  for (var i = 0; i < VERSIONS.length; i++) {
    if (VERSIONS[i] === cur) { idx = i; break }
  }
  return VERSIONS[(idx + 1) % VERSIONS.length]
}

function parseUsfmToken(token) {
  // e.g. JHN.1.14 or ISA.43.18
  var parts = String(token || "").toUpperCase().split(".")
  if (parts.length < 3) return null
  var book = USFM_BOOKS[parts[0]]
  if (!book) return null
  var chapter = parseInt(parts[1], 10)
  var verse = parseInt(parts[2], 10)
  if (!chapter || !verse) return null
  return { book: book, chapter: chapter, verse: verse, usfmBook: parts[0] }
}

function usfmListToReference(usfmList) {
  if (!usfmList || !usfmList.length) return ""
  var parsed = []
  for (var i = 0; i < usfmList.length; i++) {
    var p = parseUsfmToken(usfmList[i])
    if (p) parsed.push(p)
  }
  if (!parsed.length) return ""
  var first = parsed[0]
  var last = parsed[parsed.length - 1]
  if (parsed.length === 1)
    return first.book + " " + first.chapter + ":" + first.verse
  if (first.book === last.book && first.chapter === last.chapter)
    return first.book + " " + first.chapter + ":" + first.verse + "-" + last.verse
  if (first.book === last.book)
    return first.book + " " + first.chapter + ":" + first.verse + "-" + last.chapter + ":" + last.verse
  return first.book + " " + first.chapter + ":" + first.verse
}


function tooLarge(raw, maxBytes) {
  return String(raw || "").length > maxBytes
}

function clampChars(s, maxChars) {
  var t = String(s || "")
  if (t.length <= maxChars) return t
  return t.slice(0, maxChars)
}

// Strip markup/control so remote text is safe for QML Text (default AutoText).
function sanitizeDisplayText(s, maxChars) {
  var t = String(s || "")
  // Drop NULs and other C0 controls except tab/newline
  t = t.replace(/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/g, "")
  // Neutralize tag-like sequences AutoText might interpret
  t = t.replace(/</g, "‹").replace(/>/g, "›")
  return clampChars(t, maxChars || MAX_VERSE_CHARS)
}

function parseYouVersionVotd(raw, date) {
  try {
    if (tooLarge(raw, MAX_YOUVERSION_BYTES)) return ""
    var data = JSON.parse(String(raw || ""))
    var list = data && data.votd ? data.votd : null
    if (!list || !list.length) return ""
    var doy = dayOfYear(date)
    var entry = null
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].day === doy) { entry = list[i]; break }
    }
    if (!entry || !entry.usfm) return ""
    return usfmListToReference(entry.usfm)
  } catch (e) {
    return ""
  }
}

function midvashUrl(reference, version) {
  var ver = normalizeVersion(version).toLowerCase()
  var ref = encodeURIComponent(String(reference || "").replace(/^\s+|\s+$/g, ""))
  return "https://api.midvash.com/v1/passages?refs=" + ref + "&version=" + ver
}

function parseMidvash(raw, dateKey, version) {
  try {
    if (tooLarge(raw, MAX_MIDVASH_BYTES)) return emptyVerse()
    var data = JSON.parse(String(raw || ""))
    var item = data && data.data && data.data.length ? data.data[0] : null
    if (!item || !item.text || !item.reference) return emptyVerse()
    return {
      text: sanitizeDisplayText(String(item.text).replace(/^\s+|\s+$/g, ""), MAX_VERSE_CHARS),
      reference: sanitizeDisplayText(String(item.reference).replace(/^\s+|\s+$/g, ""), MAX_REFERENCE_CHARS),
      version: normalizeVersion(version || item.version),
      date: dateKey || todayKey()
    }
  } catch (e) {
    return emptyVerse()
  }
}

function parseCache(raw) {
  try {
    if (tooLarge(raw, MAX_CACHE_BYTES)) return emptyVerse()
    var data = JSON.parse(String(raw || ""))
    if (!data || !data.text || !data.reference) return emptyVerse()
    return {
      text: sanitizeDisplayText(data.text, MAX_VERSE_CHARS),
      reference: sanitizeDisplayText(data.reference, MAX_REFERENCE_CHARS),
      version: normalizeVersion(data.version),
      date: clampChars(String(data.date || ""), 32)
    }
  } catch (e) {
    return emptyVerse()
  }
}

function parsePrefs(raw) {
  try {
    if (tooLarge(raw, MAX_PREFS_BYTES)) return { version: DEFAULT_VERSION }
    var data = JSON.parse(String(raw || ""))
    return { version: normalizeVersion(data && data.version) }
  } catch (e) {
    return { version: DEFAULT_VERSION }
  }
}

function prefsPayload(version) {
  return JSON.stringify({ version: normalizeVersion(version) })
}

function cachePayload(verse) {
  return JSON.stringify({
    text: verse.text,
    reference: verse.reference,
    version: normalizeVersion(verse.version),
    date: verse.date || todayKey()
  })
}

function shortLabel(reference) {
  var ref = String(reference || "").replace(/^\s+|\s+$/g, "")
  if (!ref) return ""
  return ref.length > 18 ? ref.slice(0, 16) + "…" : ref
}

function bibleComUrl(reference, version) {
  var q = encodeURIComponent(String(reference || "").replace(/^\s+|\s+$/g, ""))
  var ver = normalizeVersion(version).toLowerCase()
  return "https://www.bible.com/search/bible?q=" + q + "&version_id=" + ({
    "esv": "59",
    "niv": "111",
    "kjv": "1"
  }[ver] || "59")
}

function clipboardText(verse) {
  var body = String(verse.text || "")
  var ref = String(verse.reference || "")
  var ver = String(verse.version || "")
  if (!body) return ""
  if (ref && ver) return body + "\n\n— " + ref + " (" + ver + ")"
  if (ref) return body + "\n\n— " + ref
  return body
}
