import Foundation
import PhotoReading

/// Writes one self-contained page. It makes no network requests and holds your photos, so
/// it's saved outside any repository in a folder only you can open.
public enum Report {
    public static var home: URL {
        URL.applicationSupportDirectory.appending(path: "PhotoProbe", directoryHint: .isDirectory)
    }

    public static func write(_ records: [ProbeRecord], _ summary: ProbeSummary, to parent: URL = home, now: Date = .now) throws -> URL {
        let stamp = now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted))
        let folder = parent.appending(path: "run-\(stamp)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(records).write(to: folder.appending(path: "results.json"))
        let page = folder.appending(path: "report.html")
        try Data(html(records, summary).utf8).write(to: page)
        return page
    }

    static func escape(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;")
    }

    static func card(_ record: ProbeRecord) -> String {
        let image = record.thumbnail.map { "<img alt=\"\" src=\"data:image/jpeg;base64,\($0.base64EncodedString())\">" } ?? "<div class=\"none\">\(escape(record.copyNote ?? "No copy on this Mac"))</div>"
        guard let reading = record.reading else {
            return "<article class=\"failed\">\(image)<p>Not read: \(escape(record.failure?.rawValue ?? "unknown"))</p></article>"
        }
        func tags(_ words: [String], _ group: String) -> String {
            words.map { "<button type=\"button\" class=\"tag \(group)\" aria-pressed=\"false\">\(escape($0))</button>" }.joined()
        }
        let all = tags(reading.activityTags, "doing") + tags(reading.sceneTags, "place")
            + tags(reading.occasionTags, "event") + tags(reading.things, "thing")
        let vision = record.visionLabels.isEmpty ? "nothing it was sure of" : record.visionLabels.map(escape).joined(separator: ", ")
        let dropped = record.droppedActivities.isEmpty ? "" : "<p class=\"meta\">Dropped, SigLIP 2 disagreed: \(record.droppedActivities.map(\.rawValue).joined(separator: ", "))</p>"
        let faces = record.faces == 0 ? "" : record.faces == 1 ? " · 1 face" : " · \(record.faces) faces"
        return """
            <article data-photo="\(record.order)">\(image)<p class="caption">\(escape(reading.caption))</p><div class="tags">\(all)</div>\(dropped)\
            <p class="meta">Vision says: \(vision)</p><p class="meta">\(reading.kind.rawValue)\(faces)</p>\
            <div class="judge"><button type="button" class="good" aria-pressed="false">Rest are right</button><button type="button" class="missed" aria-pressed="false">Missed the point</button></div></article>
            """
    }

    static func html(_ records: [ProbeRecord], _ summary: ProbeSummary) -> String {
        """
        <!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'">
        <title>PhotoProbe report</title><style>
        body{margin:0;background:#faf6ef;color:#1a1614;font:16px/1.5 Georgia,serif}
        header,main{max-width:1240px;margin:0 auto;padding:32px 28px}h1{font-size:38px;font-weight:400;letter-spacing:-.02em;margin:0 0 12px}
        ul{padding-left:20px;margin:0 0 20px}#score{position:sticky;top:0;z-index:1;background:#f4ecdd;border-block:1px solid #d8c9ad;padding:12px 28px;text-align:center;font-size:18px}
        main{display:grid;grid-template-columns:repeat(auto-fill,minmax(270px,1fr));gap:32px 24px}article{display:flex;flex-direction:column;gap:8px}
        img,.none{width:100%;aspect-ratio:4/3;object-fit:cover;border-radius:6px;background:#ede3cf}.none{display:grid;place-items:center}
        p{margin:0}.meta{font-size:14px;color:#6b625a}.tags,.judge{display:flex;flex-wrap:wrap;gap:6px}
        button{font:inherit;font-size:15px;min-height:34px;padding:2px 11px;border:1px solid transparent;border-radius:6px;color:#1a1614;cursor:pointer}
        .doing{background:#e2d6e2}.place{background:#cfdee1}.event{background:#f3d3e2}.thing{background:#ede3cf}
        .tag[aria-pressed=true]{background:none;border-color:#8f0044;color:#8f0044;text-decoration:line-through}
        .judge button{background:none;border-color:#6b625a}.judge [aria-pressed=true]{background:#1a1614;color:#faf6ef}
        :focus-visible{outline:2px solid #cb0162;outline-offset:3px}
        </style></head><body>
        <header><h1>What the built-in model saw</h1><ul>\(summary.lines.map { "<li>\(escape($0))</li>" }.joined())</ul>
        <p>Click any tag that's wrong, then "Rest are right". Use "Missed the point" when the tags are true but useless. Only photos you've judged count.</p></header>
        <div id="score" role="status"></div><main>\(records.map(card).joined(separator: "\n"))</main>
        <script>
        const key='photoprobe'+location.pathname,saved=(()=>{try{return JSON.parse(localStorage.getItem(key))||{}}catch{return{}}})();
        const cards=[...document.querySelectorAll('[data-photo]')];
        const on=b=>b.getAttribute('aria-pressed')==='true';
        cards.forEach(c=>{const bs=[...c.querySelectorAll('button')];(saved[c.dataset.photo]||[]).forEach(i=>bs[i]?.setAttribute('aria-pressed','true'));
        bs.forEach(b=>b.onclick=()=>{b.setAttribute('aria-pressed',String(!on(b)));saved[c.dataset.photo]=bs.flatMap((x,i)=>on(x)?[i]:[]);try{localStorage.setItem(key,JSON.stringify(saved))}catch{}score()})});
        function score(){let judged=0,tags=0,wrong=0,missed=0;cards.forEach(c=>{const t=[...c.querySelectorAll('.tag')],w=t.filter(on).length,m=on(c.querySelector('.missed'));
        if(!w&&!m&&!on(c.querySelector('.good')))return;judged++;tags+=t.length;wrong+=w;missed+=m});
        document.getElementById('score').textContent=judged?`${judged} photos judged. ${tags?Math.round((tags-wrong)/tags*100):0}% of ${tags} tags right. ${missed} missed the point.`:'Nothing judged yet.'}score();
        </script></body></html>
        """
    }
}
