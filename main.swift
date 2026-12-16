import Cocoa
import SystemConfiguration
let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
let cloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/MacBook Sync")
func slot(_ value:String) -> String {
    switch value {
    case "M5","A": return "A"
    case "M3","B": return "B"
    default: return ""
    }
}
let role = slot(CommandLine.arguments.dropFirst().first ?? UserDefaults.standard.string(forKey:"role") ?? "")
let valid = !role.isEmpty
let other = role == "A" ? "B" : "A"
let legacy = other == "A" ? "M5" : "M3"
func localName() -> String {
    (SCDynamicStoreCopyLocalHostName(nil) as String?) ?? ProcessInfo.processInfo.hostName
}
struct Entry: Codable {
    let name, version, id: String
    var key: String {
        if ["OrcaSlicer","Raspberry Pi Imager"].contains(name) { return name }
        return id.lowercased()
    }
}
struct Snapshot: Codable {
    let date: Date
    let apps: [Entry]
    var host: String? = nil
}
func scan() throws -> Snapshot {
    var apps = [Entry]()
    var seen = Set<String>()
    func visit(_ root: URL, _ depth: Int) throws {
        for url in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:nil,options:.skipsHiddenFiles) {
            if url.pathExtension.lowercased() == "app" {
                guard seen.insert(url.resolvingSymlinksInPath().path).inserted else { continue }
                let filename = url.deletingPathExtension().lastPathComponent
                let wrapped = NSDictionary(contentsOf:url.appendingPathComponent("WrappedBundle/Info.plist"))
                let name = wrapped?["CFBundleDisplayName"] as? String ?? wrapped?["CFBundleName"] as? String ?? filename
                if name.hasPrefix("Uninstall ") { continue }
                let plist = wrapped ?? NSDictionary(contentsOf:url.appendingPathComponent("Contents/Info.plist"))
                apps.append(Entry(name:name, version:plist?["CFBundleShortVersionString"] as? String ?? "?",
                                  id:plist?["CFBundleIdentifier"] as? String ?? "bezID:"+url.lastPathComponent))
            } else if depth > 0, let v = try? url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]), v.isDirectory == true, v.isSymbolicLink != true {
                try visit(url,depth-1)
            }
        }
    }
    try visit(URL(fileURLWithPath:"/Applications"),1)
    let local = home.appendingPathComponent("Applications")
    if fm.fileExists(atPath:local.path) { try visit(local,1) }
    return Snapshot(date:Date(),apps:apps,host:localName())
}
func file(_ r:String) -> URL { cloud.appendingPathComponent("Watch-"+r+".json") }
func peer() throws -> Snapshot {
    for key in [other,legacy] where fm.fileExists(atPath:file(key).path) {
        return try JSONDecoder().decode(Snapshot.self,from:Data(contentsOf:file(key)))
    }
    let old = cloud.appendingPathComponent(legacy+".tsv")
    let rows = try String(contentsOf:old,encoding:.utf8).components(separatedBy:.newlines).dropFirst()
    let entries = rows.compactMap { row -> Entry? in
        let c = row.components(separatedBy:"\t")
        return c.count >= 3 ? Entry(name:c[1],version:c[2],id:c[0]) : nil
    }
    guard !entries.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    return Snapshot(date:try old.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate ?? .distantPast,apps:entries)
}
func labels(_ a:Snapshot,_ b:Snapshot) -> (String,String) {
    let x = a.host ?? "Mac A", y = b.host ?? "Mac B"
    return x == y ? (x+" (A)",y+" (B)") : (x,y)
}
func compare(_ first:Snapshot,_ second:Snapshot) -> [String] {
    let (left,right) = labels(first,second)
    let a = Dictionary(grouping:first.apps,by:{$0.key})
    let b = Dictionary(grouping:second.apps,by:{$0.key})
    var groups = [[String]](repeating:[],count:4)
    for k in Set(a.keys).union(b.keys) {
        let x = a[k] ?? [], y = b[k] ?? []
        let n = (x+y)[0].name
        func versions(_ entries:[Entry]) -> String { entries.map{$0.version}.sorted().joined(separator:", ") }
        if x.isEmpty { groups[1].append(n+"   "+versions(y)) }
        else if y.isEmpty { groups[0].append(n+"   "+versions(x)) }
        else if versions(x) != versions(y) { groups[2].append(n+"    "+versions(x)+"  →  "+versions(y)) }
        if x.count > 1 || y.count > 1 || versions(x+y).contains("?") { groups[3].append(n+"   ("+String(x.count)+" / "+String(y.count)+")") }
    }
    var lines = [String]()
    for (i,title) in ["Chybí na "+right,"Chybí na "+left,"Verze    "+left+" → "+right,"Duplicita nebo neznámá verze"].enumerated() where !groups[i].isEmpty {
        lines += ["\n"+title+"  ·  "+String(groups[i].count)] + groups[i].sorted().map{"    "+$0}
    }
    return lines
}
func report() throws -> String {
    let s = try scan()
    guard valid, !s.apps.isEmpty else { throw CocoaError(.fileWriteUnknown) }
    let data = try JSONEncoder().encode(s)
    let cache = home.appendingPathComponent("Library/Caches/MacPairWatch")
    try fm.createDirectory(at:cache,withIntermediateDirectories:true)
    try data.write(to:cache.appendingPathComponent(role+".json"),options:.atomic)
    var warning = ""
    do { try data.write(to:file(role),options:.atomic) }
    catch { warning = "Zápis na iCloud selhal. Kopie je uložená lokálně.\n" }
    let p = try peer()
    let (a,b) = role == "A" ? (s,p) : (p,s)
    func stamp(_ t:Snapshot) -> String { "\(t.apps.count) položek  ·  "+DateFormatter.localizedString(from:t.date,dateStyle:.short,timeStyle:.short) }
    if Date().timeIntervalSince(p.date)>3600 { warning += "Pozor, inventura druhého Macu je starší než hodinu.\n" }
    let lines = compare(a,b)
    let (left,right) = labels(a,b)
    return warning+left+"    "+stamp(a)+"\n"+right+"    "+stamp(b)+"\n"+(lines.isEmpty ? "Verze a seznamy se shodují." : lines.joined(separator:"\n"))
}
if CommandLine.arguments.contains("--test") {
    let s = Snapshot(date:Date(),apps:[Entry(name:"A",version:"1",id:"a")])
    let t = Snapshot(date:Date(),apps:[Entry(name:"A",version:"2",id:"a"),Entry(name:"B",version:"1",id:"b")])
    precondition(compare(s,s).isEmpty && compare(s,t).count == 4 && compare(t,s).first!.contains("Mac B"))
    var x = s, y = t
    x.host = "Office"; y.host = "Office"
    precondition(labels(x,y) == ("Office (A)","Office (B)"))
    y.host = "Travel"
    precondition(compare(x,y).joined().contains("Office → Travel"))
    precondition(slot("M5") == "A" && slot("M3") == "B" && slot("unknown").isEmpty)
    let old = try JSONDecoder().decode(Snapshot.self,from:Data(#"{"date":0,"apps":[]}"#.utf8))
    precondition(old.host == nil)
    print("OK"); exit(0)
}
if valid { UserDefaults.standard.set(role,forKey:"role") }
if CommandLine.arguments.contains("--report") { print(try report()); exit(0) }
final class Monitor:NSObject,NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:650,height:590),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
    let view = NSTextView()
    var busy = false
    func applicationDidFinishLaunching(_ note:Notification) {
        item.button?.title = "⇄ "+String(localName().prefix(18))
        item.button?.target = self
        item.button?.action = #selector(show)
        panel.title = "MacPairWatch  ·  "+localName()
        panel.isReleasedWhenClosed = false
        panel.center()
        let root = panel.contentView!
        let scroll = NSScrollView(frame:NSRect(x:16,y:55,width:618,height:520))
        scroll.autoresizingMask = [.width,.height]
        scroll.hasVerticalScroller = true
        view.frame = scroll.bounds
        view.isEditable = false
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.textContainerInset = NSSize(width:12,height:10)
        view.font = .systemFont(ofSize:14)
        scroll.documentView = view
        root.addSubview(scroll)
        for (i,title) in ["Zkontrolovat","Otevřít složku","Ukončit"].enumerated() {
            let b = NSButton(title:title,target:self,action:[#selector(update),#selector(folder),#selector(quit)][i])
            b.frame = NSRect(x:16+i*155,y:12,width:150,height:32)
            root.addSubview(b)
        }
        Timer.scheduledTimer(timeInterval:900,target:self,selector:#selector(update),userInfo:nil,repeats:true)
        if CommandLine.arguments.contains("--background") { update() } else { show() }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool { show(); return true }
    @objc func show(){ panel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true); update() }
    @objc func folder(){ NSWorkspace.shared.open(cloud) }
    @objc func quit(){ NSApp.terminate(nil) }
    @objc func update(){
        if busy { return }
        busy = true
        if view.string.isEmpty { view.string = "Kontroluji aplikace…" }
        DispatchQueue.global().async {
            let result:String
            do { result = try report() } catch { result = "Kontrola selhala. Ověř dostupnost složky MacBook Sync a inventury druhého Macu.\n"+error.localizedDescription }
            DispatchQueue.main.async {
                self.panel.title = "MacPairWatch  ·  "+localName()
                self.view.string = result
                self.item.button?.title = "⇄ "+String(localName().prefix(18))+(result.contains("se shodují") && !result.contains("Pozor,") && !result.contains("Zápis na iCloud selhal") ? " ✓" : " •")
                self.busy = false
            }
        }
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let monitor = Monitor()
app.delegate = monitor
app.run()
