import AppKit
import CryptoKit

private struct DockItem: Codable, Equatable {
    let path: String
    let bundle: String
    init?(_ tile: [String:Any]) {
        guard tile["tile-type"] as? String == "file-tile",
              let data = tile["tile-data"] as? [String:Any],
              let file = data["file-data"] as? [String:Any],
              let raw = file["_CFURLString"] as? String,
              let url = URL(string:raw), url.isFileURL, url.pathExtension == "app" else {return nil}
        path = url.path.hasPrefix(home.path+"/") ? "~"+url.path.dropFirst(home.path.count) : url.path
        bundle = data["bundle-identifier"] as? String ?? Bundle(url:url)?.bundleIdentifier ?? ""
    }
    func tile() throws -> [String:Any] {
        let local = URL(fileURLWithPath:(path as NSString).expandingTildeInPath).standardizedFileURL
        let roots = ["/Applications/","/System/Applications/",home.path+"/Applications/"]
        guard roots.contains(where:{local.path.hasPrefix($0)}),local.pathExtension=="app" else {throw Problem("Nepodporovaná cesta v Docku.")}
        var url=local
        if !FileManager.default.fileExists(atPath:url.path) {
            guard !bundle.isEmpty,let found=NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundle),
                  roots.contains(where:{found.path.hasPrefix($0)}) else {throw Problem("Chybí "+local.lastPathComponent)}
            url=found
        }
        let label=url.deletingPathExtension().lastPathComponent
        return ["tile-type":"file-tile","tile-data":["file-label":label,"file-data":["_CFURLString":url.absoluteString,"_CFURLStringType":15],"bundle-identifier":bundle]]
    }
}

func syncDock(_ key: SymmetricKey) throws -> String {
    let domain="com.apple.dock" as CFString, name="persistent-apps" as CFString
    _=CFPreferencesAppSynchronize(domain)
    guard let original=CFPreferencesCopyAppValue(name,domain) as? [[String:Any]] else {throw Problem("Dock nelze přečíst.")}
    let current=original.compactMap(DockItem.init)
    let packet=cloud.appendingPathComponent("Dock-A.mpw")
    let context=Data("MacPairWatch.Dock.A.v1".utf8)
    let receipt=cloud.appendingPathComponent("Dock-B.ack")
    func tag(_ data:Data)->Data { Data(HMAC<SHA256>.authenticationCode(for:Data("Dock-B".utf8)+data,using:key)) }
    if role=="A" {
        guard current.count==original.count,!current.isEmpty else {throw Problem("Dock obsahuje nestandardní položku.")}
        let bytes=try JSONEncoder().encode(current)
        if let old=try? Data(contentsOf:packet),let box=try? AES.GCM.SealedBox(combined:old),
           let plain=try? AES.GCM.open(box,using:key,authenticating:context),
           (try? JSONDecoder().decode([DockItem].self,from:plain))==current {
                if (try? Data(contentsOf:receipt))==tag(old),
                   let time=(try? fm.attributesOfItem(atPath:receipt.path))?[.modificationDate] as? Date {
                    return "Shoda · "+String(current.count)+" · potvrzeno "+stamp(time)
                }
                return "Čekám na potvrzení · "+String(current.count)
           }
        let sealed=try AES.GCM.seal(bytes,using:key,authenticating:context)
        guard let data=sealed.combined else{throw Problem("Dock nelze zašifrovat.")}
        try atomic(data,packet)
        return "Odesláno · "+String(current.count)
    }
    guard fm.fileExists(atPath:packet.path) else{return "Čekám na první Mac"}
    let incoming=try Data(contentsOf:packet)
    let bytes=try AES.GCM.open(AES.GCM.SealedBox(combined:incoming),using:key,authenticating:context)
    let items=try JSONDecoder().decode([DockItem].self,from:bytes)
    guard !items.isEmpty,items.count<=256 else {throw Problem("Neplatný seznam Docku.")}
    let tiles=try items.map{try $0.tile()}
    if current==tiles.compactMap(DockItem.init),current.count==original.count {
        let token=tag(incoming)
        let time=(try? fm.attributesOfItem(atPath:receipt.path))?[.modificationDate] as? Date ?? .distantPast
        if (try? Data(contentsOf:receipt)) != token || time.timeIntervalSinceNow < -600 {try atomic(token,receipt)}
        return "Shoda · "+String(items.count)
    }
    let backup=storage.appendingPathComponent("Dock/Zalohy")
    let saved=try PropertyListSerialization.data(fromPropertyList:original,format:.binary,options:0)
    try atomic(saved,backup.appendingPathComponent(digest(saved)+".plist"))
    CFPreferencesSetAppValue(name,tiles as CFArray,domain)
    guard CFPreferencesAppSynchronize(domain) else{throw Problem("Zápis Docku selhal.")}
    let task=Process()
    task.executableURL=URL(fileURLWithPath:"/usr/bin/killall")
    task.arguments=["-u",NSUserName(),"Dock"]
    try task.run()
    task.waitUntilExit()
    return "Převzato · "+String(items.count)
}
