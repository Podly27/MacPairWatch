import SwiftUI
import CryptoKit

private func secureWrite(_ bytes:Data,_ url:URL)throws {
    let dir=url.deletingLastPathComponent()
    try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    let tmp=dir.appendingPathComponent(".mpw-"+UUID().uuidString)
    let fd=open(tmp.path,O_WRONLY|O_CREAT|O_EXCL,0o600)
    guard fd>=0 else{throw Problem("Nelze založit chráněný soubor.")}
    defer{try? fm.removeItem(at:tmp)}
    let file=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
    try file.write(contentsOf:bytes)
    try file.close()
    guard rename(tmp.path,url.path)==0 else{throw Problem("Zápis selhal.")}
}
private func publish(_ bytes:Data,_ url:URL)throws{
    if (try? Data(contentsOf:url)) != bytes {try atomic(bytes,url)}
}
private let folderStore=storage.appendingPathComponent("Folders")
private let relay=cloud.appendingPathComponent("Folders")
private func folderKey()throws -> (String,SymmetricKey)? {
    let path=folderStore.appendingPathComponent("private.key")
    if !fm.fileExists(atPath:path.path){try secureWrite(Curve25519.KeyAgreement.PrivateKey().rawRepresentation,path)}
    let sk=try Curve25519.KeyAgreement.PrivateKey(rawRepresentation:Data(contentsOf:path))
    let pub=sk.publicKey.rawRepresentation
    try publish(pub,relay.appendingPathComponent(role+".pub"))
    let peer=relay.appendingPathComponent(other+".pub")
    guard let raw=try? Data(contentsOf:peer) else{try? fm.startDownloadingUbiquitousItem(at:peer);return nil}
    guard raw != pub else{throw Problem("Neplatný protějšek.")}
    let secret=try sk.sharedSecretFromKeyAgreement(with:Curve25519.KeyAgreement.PublicKey(rawRepresentation:raw))
    let context=role=="A" ? pub+raw : raw+pub
    return (digest(context),secret.hkdfDerivedSymmetricKey(using:SHA256.self,salt:context,sharedInfo:Data("MPW.folders.v1".utf8),outputByteCount:32))
}
private struct Revision:Codable,Equatable {
    var a=0,b=0
    var data:Data
    func newer(_ x:Revision)->Bool {a>=x.a && b>=x.b && (a>x.a || b>x.b)}
}
private typealias Files=[String:Revision]
private func validPath(_ name:String)->Bool {
    !name.split(separator:"/",omittingEmptySubsequences:false).contains{ $0.isEmpty || $0=="." || $0==".." || $0.contains("\0") }
}
private func checkDir(_ url:URL)throws {
    guard try fm.attributesOfItem(atPath:url.path)[.type] as? FileAttributeType == .typeDirectory else{throw Problem("Odkaz místo složky.")}
}
private func syncFiles(_ name:String,_ key:SymmetricKey,_ pair:String,root:URL=home,state:URL=folderStore,shared:URL=relay,side:String=role)throws->String{
    guard validPath(name),!["library",".trash"].contains(name.lowercased().split(separator:"/").first.map(String.init) ?? "") else{throw Problem("Nepodporovaná cesta.")}
    let enc=JSONEncoder()
    enc.outputFormatting=[.sortedKeys]
    let dec=JSONDecoder()
    let id=digest(Data((pair+":"+name).utf8))
    let cache=state.appendingPathComponent(id+".json")
    var files=try fm.fileExists(atPath:cache.path) ? dec.decode(Files.self,from:Data(contentsOf:cache)) : [:]
    var folder=root
    for part in name.split(separator:"/"){folder.appendPathComponent(String(part));try checkDir(folder)}
    var size=0
    var seen=Set<String>()
    func scanDir(_ dir:URL,_ prefix:String)throws{
        for url in try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil){
            let path=prefix+url.lastPathComponent
            if path==".DS_Store" || url.lastPathComponent.hasPrefix(".mpw-") {continue}
            let attr=try fm.attributesOfItem(atPath:url.path)
            if attr[.type] as? FileAttributeType == .typeDirectory {try scanDir(url,path+"/");continue}
            guard attr[.type] as? FileAttributeType == .typeRegular else{continue}
            size += (attr[.size] as? NSNumber)?.intValue ?? 0
            guard size<=maxBytes,seen.count<5000 else{throw Problem("Limit 25 MB nebo 5000 souborů.")}
            let data=try Data(contentsOf:url)
            seen.insert(path)
            if files[path]?.data != data {
                var r=files[path] ?? Revision(data:data)
                if side=="A"{r.a+=1}else{r.b+=1}
                r.data=data;files[path]=r
            }
        }
    }
    try scanDir(folder,"")
    files=files.filter{seen.contains($0.key)}
    func packet(_ s:String)->URL{shared.appendingPathComponent(id+"-"+s+".mpw")}
    func read(_ s:String)throws->Files?{
        let url=packet(s)
        guard fm.fileExists(atPath:url.path) else{try? fm.startDownloadingUbiquitousItem(at:url);return nil}
        let box=try AES.GCM.SealedBox(combined:Data(contentsOf:url))
        return try dec.decode(Files.self,from:AES.GCM.open(box,using:key,authenticating:Data((id+s).utf8)))
    }
    let peer=try read(side=="A" ? "B":"A")
    var conflicts=0
    for (path,r) in peer ?? [:] {
        guard validPath(path),r.a>=0,r.b>=0,r.a<Int.max-1,r.b<Int.max-1 else{throw Problem("Neplatná revize.")}
        let old=files[path]
        if let old {
            if old.data==r.data {files[path]=Revision(a:max(old.a,r.a),b:max(old.b,r.b),data:r.data);continue}
            if old.newer(r){continue}
            let conflict = !r.newer(old)
            let saved=conflict ? r.data : old.data
            let backup=state.appendingPathComponent("Zalohy/"+id+"/"+digest(saved)+"/"+path)
            if !fm.fileExists(atPath:backup.path){try secureWrite(saved,backup)}
            if conflict{conflicts+=1;continue}
        }
        size += r.data.count-(old?.data.count ?? 0)
        guard size<=maxBytes else{throw Problem("Výsledná složka přesahuje 25 MB.")}
        var parent=folder
        for part in path.split(separator:"/").dropLast(){
            parent.appendPathComponent(String(part))
            if !fm.fileExists(atPath:parent.path){try fm.createDirectory(at:parent,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])}
            try checkDir(parent)
        }
        let target=folder.appendingPathComponent(path)
        if let attr=try? fm.attributesOfItem(atPath:target.path){
            guard attr[.type] as? FileAttributeType == .typeRegular,let old,try Data(contentsOf:target)==old.data else{throw Problem("Soubor se změnil nebo je odkaz.")}
        }else if old != nil {throw Problem("Soubor mezitím zmizel.")}
        try secureWrite(r.data,target)
        files[path]=r
    }
    let bytes=try enc.encode(files)
    if (try? Data(contentsOf:cache)) != bytes {try secureWrite(bytes,cache)}
    if try read(side) != files {
        let box=try AES.GCM.seal(bytes,using:key,authenticating:Data((id+side).utf8))
        try atomic(box.combined!,packet(side))
    }
    if conflicts>0{return "Konflikty: \(conflicts) · druhé verze v zálohách"}
    return (peer==files ? "Shoda" : "Čekám na druhý Mac")+" · \(files.count)"
}

extension Dashboard {
    func refreshFolders(){
        let names=folderNames, approved=prefs.string(forKey:"folderPair")
        queue.async{
            do{
                let pair=try folderKey()
                var results=[String:String]()
                if let (id,key)=pair,approved==id {
                    for name in names {
                        do{results[name]=try syncFiles(name,key,id)}
                        catch{results[name]=error.localizedDescription}
                    }
                }
                let report=results
                DispatchQueue.main.async{self.fingerprint=pair?.0 ?? "";self.folderResults=report;self.folderError=""}
            }catch{DispatchQueue.main.async{self.folderError=error.localizedDescription;self.fingerprint=""}}
        }
    }
    func selectFolder(_ ssh:Bool){
        var url=home.appendingPathComponent(".ssh")
        if !ssh{
            let panel=NSOpenPanel()
            panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.showsHiddenFiles=true;panel.directoryURL=home
            guard panel.runModal() == .OK,let chosen=panel.url else{return}
            url=chosen
        }
        do{
            if ssh && !fm.fileExists(atPath:url.path){try fm.createDirectory(at:url,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])}
            let path=url.standardizedFileURL.path
            guard path.hasPrefix(home.path+"/"),url.resolvingSymlinksInPath().path==path else{throw Problem("Vyber složku v domovském adresáři bez odkazů.")}
            let name=String(path.dropFirst(home.path.count+1))
            guard !folderNames.contains(where:{$0==name || name.hasPrefix($0+"/") || $0.hasPrefix(name+"/")}) else{throw Problem("Složka už je zahrnutá.")}
            let alert=NSAlert()
            alert.messageText="Synchronizovat ~/"+name+"?"
            alert.informativeText="Obousměrně včetně skrytých souborů a soukromých klíčů. Přijímej pouze z důvěryhodného Macu. Změny konfigurace SSH mohou ovlivnit přístup a spouštění příkazů."
            alert.addButton(withTitle:"Přidat");alert.addButton(withTitle:"Zrušit")
            guard alert.runModal() == .alertFirstButtonReturn else{return}
            folderNames.append(name);prefs.set(folderNames,forKey:"folderNames");refreshFolders()
        }catch{folderError=error.localizedDescription}
    }
}
struct FolderPanel:View{
    @ObservedObject var m:Dashboard
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            Text("Domovské složky · šifrovaně přes iCloud").font(.headline)
            Text("Na obou Macích porovnej kód a potvrď shodu. Potom přidej stejné složky na obou stranách. Přenášejí se i soukromé klíče.")
            if m.fingerprint.isEmpty {Text("Čekám na párování s druhým Macem…")}
            else {
                Text(String(m.fingerprint.prefix(24))).font(.title2.monospaced())
                if m.approvedPair != m.fingerprint {
                    Button("Kód na obou Macích souhlasí"){m.approvedPair=m.fingerprint;prefs.set(m.fingerprint,forKey:"folderPair");m.refreshFolders()}
                } else {
                    HStack{
                        Button("Přidat ~/.ssh"){m.selectFolder(true)}.disabled(m.folderNames.contains(".ssh"))
                        Button("Přidat složku…"){m.selectFolder(false)}
                        Button("Zálohy"){let u=folderStore.appendingPathComponent("Zalohy");if !NSWorkspace.shared.open(u){NSWorkspace.shared.open(folderStore)}}
                        Button("Pozastavit párování"){m.approvedPair="";prefs.removeObject(forKey:"folderPair")}
                    }
                }
            }
            Text(m.folderError).foregroundStyle(.orange)
            List(m.folderNames,id:\.self){name in HStack{
                Text("~/"+name);Spacer();Text(m.folderResults[name] ?? "Pozastaveno")
                Button("Zastavit"){m.folderNames.removeAll{$0==name};prefs.set(m.folderNames,forKey:"folderNames")}
            }}
            Text("Do 25 MB na složku. Pouze běžné soubory bez odkazů a metadat. Mazání se nepřenáší. Při konfliktu zůstanou místní verze a kopie protějšku v zálohách. Zastavení nesmaže uložené kopie.").font(.caption)
        }.onAppear{m.refreshFolders()}
    }
}
func folderTests()throws{
    let base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? fm.removeItem(at:base)}
    let key=SymmetricKey(size:.bits256)
    func run(_ s:String)throws->String{try syncFiles(".ssh",key,"test",root:base.appendingPathComponent(s),state:base.appendingPathComponent(s+"state"),shared:base.appendingPathComponent("share"),side:s)}
    let a=base.appendingPathComponent("A/.ssh/x"),b=base.appendingPathComponent("B/.ssh/x")
    try secureWrite(Data([1]),a)
    try fm.createDirectory(at:b.deletingLastPathComponent(),withIntermediateDirectories:true)
    _=try run("A");_=try run("B")
    let first=try Data(contentsOf:b);precondition(first==Data([1]))
    try secureWrite(Data([2]),b);_=try run("B");_=try run("A")
    let second=try Data(contentsOf:a);precondition(second==Data([2]))
    try secureWrite(Data([3]),a);try secureWrite(Data([4]),b)
    _=try run("A");let x=try run("B"),y=try run("A")
    precondition(x.contains("Konflikt") && y.contains("Konflikt") && !validPath("../x"))
}
