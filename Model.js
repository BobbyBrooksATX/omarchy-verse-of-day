.pragma library

var API_URL = "https://beta.ourmanna.com/api/v1/get/?format=json&order=daily"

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

function parseOurManna(raw, dateKey) {
  try {
    var data = JSON.parse(String(raw || ""))
    var details = data && data.verse && data.verse.details ? data.verse.details : null
    if (!details || !details.text || !details.reference) return emptyVerse()
    return {
      text: String(details.text).replace(/^\s+|\s+$/g, ""),
      reference: String(details.reference).replace(/^\s+|\s+$/g, ""),
      version: String(details.version || "").replace(/^\s+|\s+$/g, ""),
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
      version: String(data.version || ""),
      date: String(data.date || "")
    }
  } catch (e) {
    return emptyVerse()
  }
}

function cachePayload(verse) {
  return JSON.stringify({
    text: verse.text,
    reference: verse.reference,
    version: verse.version,
    date: verse.date || todayKey()
  })
}

function shortLabel(reference) {
  var ref = String(reference || "").replace(/^\s+|\s+$/g, "")
  if (!ref) return ""
  // Keep bar compact: "1 Cor 1:10" style when possible
  return ref.length > 18 ? ref.slice(0, 16) + "…" : ref
}

function bibleComUrl(reference) {
  var q = encodeURIComponent(String(reference || "").replace(/^\s+|\s+$/g, ""))
  return "https://www.bible.com/search/bible?q=" + q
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
