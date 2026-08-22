.pragma library

var OURMANNA_URL = "https://beta.ourmanna.com/api/v1/get/?format=json&order=daily"
var VERSIONS = ["ESV", "NIV", "KJV"]
var DEFAULT_VERSION = "ESV"

function todayKey(date) {
  var d = date || new Date()
  var y = d.getFullYear()
  var m = d.getMonth() + 1
  var day = d.getDate()
  return y + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day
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

function midvashUrl(reference, version) {
  var ver = normalizeVersion(version).toLowerCase()
  var ref = encodeURIComponent(String(reference || "").replace(/^\s+|\s+$/g, ""))
  return "https://api.midvash.com/v1/passages?refs=" + ref + "&version=" + ver
}

function parseOurManna(raw) {
  try {
    var data = JSON.parse(String(raw || ""))
    var details = data && data.verse && data.verse.details ? data.verse.details : null
    if (!details || !details.reference) return ""
    return String(details.reference).replace(/^\s+|\s+$/g, "")
  } catch (e) {
    return ""
  }
}

function parseMidvash(raw, dateKey, version) {
  try {
    var data = JSON.parse(String(raw || ""))
    var item = data && data.data && data.data.length ? data.data[0] : null
    if (!item || !item.text || !item.reference) return emptyVerse()
    return {
      text: String(item.text).replace(/^\s+|\s+$/g, ""),
      reference: String(item.reference).replace(/^\s+|\s+$/g, ""),
      version: normalizeVersion(version || item.version),
      date: dateKey || todayKey()
    }
  } catch (e) {
    return emptyVerse()
  }
}

function parseCache(raw) {
  try {
    var data = JSON.parse(String(raw || ""))
    if (!data || !data.text || !data.reference) return emptyVerse()
    return {
      text: String(data.text),
      reference: String(data.reference),
      version: normalizeVersion(data.version),
      date: String(data.date || "")
    }
  } catch (e) {
    return emptyVerse()
  }
}

function parsePrefs(raw) {
  try {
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
  // bible.com version slugs: 59=ESV, 111=NIV, 1=KJV (search still works with q alone)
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
