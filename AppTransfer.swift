import Cocoa
import CryptoKit

private struct InstallOffer:Codable {
    let sender:String
    let uuid:UUID
    let bundleID:String
    let name:String
    let version:String
    let checksum:String
    let payload:Data?
    let suffix:String
}
private let transfers=cloud.appendingPathComponent("Instalace")
private func transferTool(_ path:String,_ args:[String])throws {
    let task=Process()
    task.executableURL=URL(fileURLWithPath:path)
    task.arguments=args
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus==0 else {throw Problem("Kontrola nebo kopírování selhalo: "+task.executableURL!.lastPathComponent)}
}
private func verifyApplication(_ url:URL)throws {
    try transferTool("/usr/bin/codesign",["--verify","--deep","--strict",url.path])
    try transferTool("/usr/sbin/spctl",["--assess","--type","execute",url.path])
}
private func fileChecksum(_ url:URL)throws->String {
    var hash=SHA256()
    let handle=try FileHandle(forReadingFrom:url)
    defer{try? handle.close()}
    while let block=try handle.read(upToCount:1024*1024),!block.isEmpty {hash.update(data:block)}
    return hash.finalize().map{String(format:"%02x",$0)}.joined()
}
private func prompt(_ title:String,_ detail:String,_ yes:String)->Bool {
    let alert=NSAlert()
    alert.messageText=title
    alert.informativeText=detail
    alert.addButton(withTitle:yes)
    alert.addButton(withTitle:"Zrušit")
    return alert.runModal() == .alertFirstButtonReturn
}
func installationRestriction(_ row:Row)->String? {
    guard row.a=="—" || row.b=="—" else{return nil}
    let version=row.a=="—" ? row.b:row.a
    switch (row.id.lowercased(),version) {
    case ("com.uranusjr.macdown","0.7.2"): return "MacDown 0.7.2 nemá podpis vyžadovaný pro přenos."
    case ("eseenetproj.juanvision.com","4.9.2"): return "iPad aplikace. Gatekeeper odmítá podpis přenesené kopie."
    default:return nil
    }
}
extension Dashboard {
    func offerInstallation(_ row:Row){
        guard let entry=own?.apps.first(where:{$0.key==row.id}),let k=key,
              let source=NSWorkspace.shared.urlForApplication(withBundleIdentifier:entry.id),
              let bundle=Bundle(url:source),bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String==entry.version
        else {error="Zdrojovou aplikaci se nepodařilo jednoznačně najít.";return}
        let picker=NSAlert()
        picker.messageText="Odeslat "+entry.name+" "+entry.version+"?"
        picker.informativeText="Aplikační balíček se přenese přes soukromý iCloud Drive. Instalaci potvrdíte na druhém Macu."
        let choice=NSButton(checkboxWithTitle:"Přiložit vlastní datový soubor…",target:nil,action:nil)
        picker.accessoryView=choice
        picker.addButton(withTitle:"Odeslat")
        picker.addButton(withTitle:"Zrušit")
        guard picker.runModal() == .alertFirstButtonReturn else{return}
        var attachment:URL?
        if choice.state == .on {
            let open=NSOpenPanel()
            open.message="Vyberte export do 25 MB. Příjemce jej najde v Příchozí/Instalace."
            guard open.runModal() == .OK,let url=open.url else{return}
            attachment=url
        }
        let dataFile=attachment
        transferMessage="Připravuji "+entry.name
        transferBusy=true
        DispatchQueue.global(qos:.utility).async {
            do {
                try verifyApplication(source)
                let payload=try dataFile.map{try snapshotFile($0)}
                let uuid=UUID()
                let dir=transfers.appendingPathComponent(uuid.uuidString)
                try fm.createDirectory(at:dir,withIntermediateDirectories:true)
                do {
                    let archive=dir.appendingPathComponent("app.zip")
                    try transferTool("/usr/bin/ditto",["-c","-k","--keepParent",source.path,archive.path])
                    let offer=InstallOffer(sender:role,uuid:uuid,bundleID:entry.id,name:source.lastPathComponent,version:entry.version,checksum:try fileChecksum(archive),payload:payload,suffix:safeExtension(dataFile?.pathExtension))
                    let sealed=try AES.GCM.seal(JSONEncoder().encode(offer),using:k)
                    guard let bytes=sealed.combined else{throw Problem("Chyba šifrování")}
                    try atomic(bytes,dir.appendingPathComponent("pro-"+other))
                } catch {try? fm.removeItem(at:dir);throw error}
                DispatchQueue.main.async{self.transferBusy=false;self.transferMessage="Odesláno. Na druhém Macu zvolte Přijaté instalace."}
            }catch{DispatchQueue.main.async{self.transferBusy=false;self.transferMessage=error.localizedDescription}}
        }
    }
    func receiveInstallation(){
        guard let k=key else{error="Čekám na spárování.";return}
        do {
            let dirs=(try? fm.contentsOfDirectory(at:transfers,includingPropertiesForKeys:nil)) ?? []
            for dir in dirs {
                let manifest=dir.appendingPathComponent("pro-"+role)
                guard let uuid=UUID(uuidString:dir.lastPathComponent),fm.fileExists(atPath:manifest.path) else{continue}
                let bytes=try Data(contentsOf:manifest)
                let offer=try JSONDecoder().decode(InstallOffer.self,from:AES.GCM.open(AES.GCM.SealedBox(combined:bytes),using:k))
                guard offer.sender==other,offer.uuid==uuid,offer.name.hasSuffix(".app"),!offer.name.contains("/"),!offer.name.hasPrefix(".") else{throw Problem("Neplatná nabídka")}
                guard prompt("Nainstalovat "+offer.name+" "+offer.version+"?",offer.bundleID+"\nCíl: ~/Applications"+(offer.payload==nil ? "" : "\nSoučástí je export dat pro ruční import."),"Nainstalovat") else{return}
                transferBusy=true
                transferMessage="Ověřuji "+offer.name
                DispatchQueue.global(qos:.utility).async {
                    do {
                        let dest=home.appendingPathComponent("Applications")
                        try fm.createDirectory(at:dest,withIntermediateDirectories:true)
                        let scratch=dest.appendingPathComponent(".mpw-"+UUID().uuidString)
                        try fm.createDirectory(at:scratch,withIntermediateDirectories:false)
                        defer{try? fm.removeItem(at:scratch)}
                        let zip=scratch.appendingPathComponent("app.zip")
                        try fm.copyItem(at:dir.appendingPathComponent("app.zip"),to:zip)
                        guard try fileChecksum(zip)==offer.checksum else{throw Problem("Archiv není úplný. Opakujte po synchronizaci iCloudu.")}
                        try transferTool("/usr/bin/ditto",["-x","-k",zip.path,scratch.path])
                        let app=scratch.appendingPathComponent(offer.name)
                        guard app.resolvingSymlinksInPath()==app.standardizedFileURL || app.resolvingSymlinksInPath().path==app.path else{throw Problem("Neplatný balíček")}
                        try verifyApplication(app)
                        guard let bundle=Bundle(url:app),bundle.bundleIdentifier==offer.bundleID,bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String==offer.version else{throw Problem("Identita aplikace nesouhlasí")}
                        let target=dest.appendingPathComponent(offer.name)
                        if let current=NSWorkspace.shared.urlForApplication(withBundleIdentifier:offer.bundleID),!current.path.hasPrefix(scratch.path+"/"),current.path != target.path {throw Problem("Aplikace již existuje na "+current.path)}
                        if let data=offer.payload {try atomic(data,storage.appendingPathComponent("Příchozí/Instalace/"+uuid.uuidString+"."+safeExtension(offer.suffix)))}
                        if fm.fileExists(atPath:target.path){
                            guard Bundle(url:target)?.bundleIdentifier==offer.bundleID,Bundle(url:target)?.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String==offer.version else{throw Problem("Cílové umístění je obsazené jinou verzí.")}
                        }else{try fm.moveItem(at:app,to:target)}
                        try fm.removeItem(at:dir)
                        DispatchQueue.main.async{self.transferBusy=false;self.transferMessage="Instalováno: "+offer.name;self.refresh()}
                    }catch{DispatchQueue.main.async{self.transferBusy=false;self.transferMessage=error.localizedDescription}}
                }
                return
            }
            transferMessage="Žádné čekající instalace."
        }catch{transferMessage=error.localizedDescription}
    }
}
