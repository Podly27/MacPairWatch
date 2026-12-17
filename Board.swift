import SwiftUI
import CryptoKit
import AppKit

let prefs=UserDefaults.standard
struct Row:Identifiable {
    let id,name,a,b:String
    var differs:Bool {
        if prefs.bool(forKey:"skipOfficeVersions"),["com.microsoft.word","com.microsoft.excel","com.microsoft.powerpoint","com.microsoft.onenote.mac","com.microsoft.onenote","com.microsoft.outlook"].contains(id),a != "—",b != "—" {return false}
        return a != b || a.contains(", ") || a.contains("?")}
}
func rows(_ a:Snapshot,_ b:Snapshot)->[Row] {
    let x=Dictionary(grouping:a.apps,by:{$0.key}),y=Dictionary(grouping:b.apps,by:{$0.key})
    func versions(_ apps:[Entry]?)->String {apps?.map{$0.version}.sorted().joined(separator:", ") ?? "—"}
    return Set(x.keys).union(y.keys).map{k in
        Row(id:k,name:(x[k] ?? y[k]!)[0].name,a:versions(x[k]),b:versions(y[k]))
    }.sorted{$0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending}
}
func channel(_ side:String,_ i:Int)->URL {cloud.appendingPathComponent("Data-\(side)-\(i).mpw")}
func inbox(_ i:Int)->URL {storage.appendingPathComponent("Příchozí/"+profiles[i])}
func stamp(_ d:Date)->String {DateFormatter.localizedString(from:d,dateStyle:.short,timeStyle:.short)}
final class Dashboard:ObservableObject {
    @Published var folderNames=prefs.stringArray(forKey:"folderNames") ?? []
    @Published var approvedPair=prefs.string(forKey:"folderPair") ?? ""
    @Published var fingerprint=""
    @Published var folderResults=[String:String]()
    @Published var folderError=""
    @Published var batteryRunning=false
    @Published var batteryLogin=false
    @Published var checking=false
    @Published var updateStatus=""
    @Published var dockEnabled=prefs.bool(forKey:"dockSync")
    @Published var dockStatus=""
    @Published var transferMessage=""
    @Published var transferBusy=false
    @Published var trainingActive=false
    @Published var trainingReport=""
    @Published var trainingBackups=[String:Int]()
    @Published var tab=0
    @Published var query=""
    @Published var all=false
    @Published var list=[Row]()
    @Published var names=("Mac A","Mac B")
    @Published var dates="Načítám inventury…"
    @Published var error=""
    @Published var linked=false
    @Published var busy=false
    @Published var lan = prefs.object(forKey:"lan") as? Bool ?? true
    @Published var hidden=Set(prefs.stringArray(forKey:"ignored") ?? [])
    @Published var paths=prefs.dictionary(forKey:"paths") as? [String:String] ?? [:]
    @Published var enabled=Set(prefs.stringArray(forKey:"enabled") ?? [])
    @Published var status=[Int:String]()
    @Published var incoming=[Int:String]()
    var key:SymmetricKey?
    var link:Nearby?
    var sentLAN=[Int:String]()
    var remote:Snapshot?
    var own:Snapshot?
    var authenticated=Date.distantPast
    var lastTry=Date()
    @Published var linkError=""
    func record(_ message:String){
        let text=ISO8601DateFormatter().string(from:Date())+" "+message
        try? atomic(Data(text.utf8),storage.appendingPathComponent("connection.txt"))
    }
    let queue=DispatchQueue(label:"local.macpairwatch.sync")
    var direct:Bool {lan && linked && Date().timeIntervalSince(authenticated)<150}
    func start(){
        guard valid else {error="Spusť instalační skript a vyber A nebo B.";return}
        // Preserve the wire slot used by the MorseSync helper on older peers.
        enabled.formIntersection(["3"])
        paths=paths.filter{$0.key=="3" && $0.value==trainingExport.path}
        prefs.set(Array(enabled),forKey:"enabled")
        prefs.set(paths,forKey:"paths")
        prefs.removeObject(forKey:"autoKAP")
        record("starting")
        configure()
        Timer.scheduledTimer(withTimeInterval:60,repeats:true){[weak self] _ in self?.refresh()}
        refresh()
    }
    func configure(){
        prefs.set(lan,forKey:"lan")
        if !lan {link?.stop(); linked=false;authenticated = .distantPast;return}
        guard let key else {return}
        if link == nil {
            let client=Nearby(key)
            client.failure={[weak self] message in self?.linkError=message;self?.record("discovery-failed")}
            client.state={[weak self] up in
                guard let m=self else{return}
                m.linked=up;m.record(up ? "connected-awaiting-auth" : "disconnected")
                if !up {m.authenticated = .distantPast;m.sentLAN.removeAll()}
                if up {m.hello()}
            }
            client.receive={[weak self] bytes in self?.accept(bytes)}
            link=client
        }
        if link?.active==false {link?.start()}
    }
    func hello(){
        guard let own,let key,linked,lan else{return}
        do {try link?.send(Envelope(sender:role,index:-1,date:Date(),payload:JSONEncoder().encode(own)).seal(key))}
        catch {authenticated = .distantPast}
    }
    func showRows(){
        guard let s=own,let p=remote else{return}
        let (a,b)=role=="A" ? (s,p):(p,s)
        names=labels(a,b);list=rows(a,b)
        dates="\(names.0)   \(stamp(a.date))     ·     \(names.1)   \(stamp(b.date))"
        if Date().timeIntervalSince(p.date)>3600 {dates += "     •  Starší než 1 h"}
    }
    func accept(_ bytes:Data){
        guard let key else{return}
        queue.async{
            do {
                let v=try Envelope.read(bytes,key,from:other)
                if v.index == -1 {
                    let p=try JSONDecoder().decode(Snapshot.self,from:v.payload)
                    DispatchQueue.main.async{
                        guard self.lan,self.linked,abs(v.date.timeIntervalSinceNow)<150 else{return}
                        let fresh = !self.direct
                        self.authenticated=Date();self.linkError="";self.record("authenticated-direct")
                        if p.date >= self.remote?.date ?? .distantPast {self.remote=p;self.showRows()}
                        if fresh {self.sentLAN.removeAll();self.hello();self.refresh()}
                    }
                } else {
                    DispatchQueue.main.async {
                        guard v.index == 3, self.paths["3"] == trainingExport.path, self.enabled.contains("3") else{return}
                        if let ack=v.receipt {
                            guard self.direct,ack.count==64 else{return}
                            self.sentLAN[v.index]=ack
                            self.status[v.index]="Přijetí potvrzeno"
                        } else {self.save(v)}
                    }
                }
            } catch {DispatchQueue.main.async{self.error="Přijatá data neprošla ověřením."}}
        }
    }
    func save(_ v:Envelope){
        let i=v.index,hash=digest(v.payload)
        guard v.date.timeIntervalSince1970 > prefs.double(forKey:"received-\(i)") else{return}
        let ext=safeExtension(v.ext)
        let dest=inbox(i).appendingPathComponent(hash+"."+ext)
        do {
            if !fm.fileExists(atPath:dest.path){try atomic(v.payload,dest)}
            guard try digest(Data(contentsOf:dest))==hash else {throw Problem("Kopie se změnila. Zkontroluj přijaté soubory.")}
            let mirror=inbox(i).appendingPathComponent("Poslední-"+other+"."+ext)
            if let existing=try? Data(contentsOf:mirror),digest(existing) != hash {
                let preserved=inbox(i).appendingPathComponent(digest(existing)+"."+ext)
                if !fm.fileExists(atPath:preserved.path){try atomic(existing,preserved)}
            }
            try atomic(v.payload,mirror)
            if direct,let key,let reply=try? Envelope(sender:role,index:i,date:Date(),payload:Data(),receipt:hash).seal(key){
                try? link?.send(reply)
            }
            prefs.set(v.date.timeIntervalSince1970,forKey:"received-\(i)")
            prefs.set(dest.path,forKey:"last-\(i)")
            incoming[i]="Přijato "+stamp(v.date)
        } catch {status[i]=error.localizedDescription}
    }
    func refresh(){
        guard valid,!busy else{return}
        busy=true;error=""
        let useLAN=direct
        if !useLAN {
            record(lan ? (key==nil ? "pairing" : "discovering") : "cloud-only")
            if lan && !linked && Date().timeIntervalSince(lastTry)>110 {
                lastTry=Date();link?.retry()
            }
        }
        refreshFolders()
        let mirrorDock=dockEnabled
        let currentKey=key
        let active=enabled, sources=paths, previous=sentLAN
        queue.async {
            defer {DispatchQueue.main.async{self.busy=false}}
            do {
                let s=try scan()
                let bytes=try JSONEncoder().encode(s)
                try atomic(bytes,storage.appendingPathComponent("local.json"))
                let resolvedKey=currentKey ?? (try? pairKey())
                if mirrorDock, let k=resolvedKey {
                    let result:String
                    do {result=try syncDock(k)} catch {result=error.localizedDescription}
                    DispatchQueue.main.async{self.dockStatus=result}
                }
                if currentKey==nil,let initial=resolvedKey{
                    DispatchQueue.main.async{self.key=initial;self.configure()}
                }
                DispatchQueue.main.async{self.own=s;self.showRows();self.hello()}
                if !useLAN {
                    do {try bytes.write(to:file(role),options:.atomic)}
                    catch {DispatchQueue.main.async{self.error="Zápis na iCloud selhal."}}
                    if let p=try? peer(){
                        DispatchQueue.main.async{if p.date >= self.remote?.date ?? .distantPast {self.remote=p;self.showRows()}}
                    } else { DispatchQueue.main.async{self.error="Čekám na inventuru druhého Macu."} }
                }
                let k:SymmetricKey
                if let resolvedKey {k=resolvedKey} else {throw Problem("Párovací klíč není dostupný. Zkontroluj iCloud Drive.")}
                let i=3
                guard active.contains("3"), let path=sources["3"], path==trainingExport.path else{return}
                if !useLAN {
                    let url=channel(other,i)
                    if fm.fileExists(atPath:url.path),let packet=try? Data(contentsOf:url){self.accept(packet)}
                }
                do {
                    let source=URL(fileURLWithPath:path)
                    if !fm.fileExists(atPath:path) {
                        DispatchQueue.main.async{self.status[i]="Čekám na "+source.lastPathComponent};return
                    }
                    let data=try snapshotFile(source)
                    guard !data.isEmpty,data.count<=maxBytes else {throw Problem("Prázdný nebo příliš velký soubor")}
                    let hash=digest(data)
                    if useLAN && previous[i]==hash {return}
                    let sent="cloud-\(i)"
                    if !useLAN && prefs.string(forKey:sent)==hash && fm.fileExists(atPath:channel(role,i).path){
                        DispatchQueue.main.async{self.status[i]="Beze změny"};return
                    }
                    let packet=try Envelope(sender:role,index:i,date:Date(),payload:data,ext:source.pathExtension).seal(k)
                    DispatchQueue.main.async{
                        guard self.enabled.contains(String(i)),self.paths[String(i)]==path else{return}
                        if useLAN,self.direct,let link=self.link,(try? link.send(packet)) != nil {
                            self.status[i]="Čekám na potvrzení";return
                        }
                        self.queue.async {
                            do {try packet.write(to:channel(role,i),options:.atomic);prefs.set(hash,forKey:sent)
                                DispatchQueue.main.async{self.status[i]="Uloženo na iCloud"}
                            }catch {DispatchQueue.main.async{self.status[i]="Chyba zápisu"}}
                        }
                    }
                }catch {DispatchQueue.main.async{self.status[i]=error.localizedDescription}}
            } catch {DispatchQueue.main.async{self.error=error.localizedDescription}}
        }
    }
    func ignore(_ id:String){
        if !hidden.insert(id).inserted {hidden.remove(id)}
        prefs.set(Array(hidden),forKey:"ignored")
    }
}
struct Board:View {
    @ObservedObject var m:Dashboard
    var filtered:[Row] {
        m.list.filter{r in
            (m.tab==2 ? m.hidden.contains(r.id) : !m.hidden.contains(r.id) && (m.all || r.differs)) &&
            (m.query.isEmpty || r.name.localizedCaseInsensitiveContains(m.query))
        }
    }
    var body:some View {
        VStack(spacing:14){
            HStack{
                Image(systemName:"arrow.left.arrow.right.circle.fill").font(.largeTitle).foregroundColor(.accentColor)
                VStack(alignment:.leading,spacing:4){
                    Text("MacPairWatch 2.4.1").font(.title2.bold())
                    Text(m.dates).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Label(m.direct ? "Přímé spojení" : "iCloud",systemImage:m.direct ? "network":"icloud").foregroundStyle(m.direct ? Color.green : Color.blue)
                Button(action:m.refresh){Label("Synchronizovat",systemImage:"arrow.clockwise")}.buttonStyle(.borderedProminent).disabled(m.busy)
            }
            if !m.error.isEmpty || !m.linkError.isEmpty {Text(m.error.isEmpty ? m.linkError:m.error).foregroundStyle(.orange).lineLimit(2)}
            Picker("",selection:$m.tab){
                Text("Aplikace").tag(0)
                Text("Dock a baterie").tag(1)
                Text("Složky").tag(4)
                Text("MorseSync").tag(3)
                Text("Ignorované (\(m.hidden.count))").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            if m.tab==4 {FolderPanel(m:m)} else if m.tab==1 {systemPanel} else if m.tab==3 {MorsePanel(model:m)} else {versions}
            Divider()
            HStack{
                Toggle("Přednostně místní síť",isOn:$m.lan).onChange(of:m.lan){_ in m.configure();m.refresh()}
                Button("Aktualizace…"){Task{await m.checkRelease()}}.disabled(m.checking)
                Text(m.updateStatus).foregroundStyle(.secondary).font(.caption)
                Spacer()
                Button("Složka iCloud"){NSWorkspace.shared.open(cloud)}
                Button("Ukončit"){NSApp.terminate(nil)}
            }
        }.padding(20).frame(minWidth:900,minHeight:540)
    }
    @AppStorage("skipOfficeVersions") var skipOffice=false
    var versions:some View {
        VStack{
            HStack{
                TextField("Hledat aplikaci",text:$m.query).textFieldStyle(.roundedBorder).frame(width:250)
                if m.tab==0 {Toggle("Včetně shodných",isOn:$m.all)
                    Toggle("Ignorovat verze Office",isOn:$skipOffice)}
                Spacer()
                Button("Přijaté instalace"){m.receiveInstallation()}.disabled(m.transferBusy)
                Text("\(filtered.count) položek").foregroundStyle(.secondary)
            }
            if !m.transferMessage.isEmpty {Text(m.transferMessage).font(.caption)}
            Table(filtered){
                TableColumn("Aplikace"){r in
                    HStack {Image(systemName:r.differs ? "exclamationmark.circle":"checkmark.circle").foregroundColor(r.differs ? .orange:.green);Text(r.name)}
                }.width(min:190)
                TableColumn(m.names.0,value:\.a).width(min:155)
                TableColumn(m.names.1,value:\.b).width(min:155)
                TableColumn("Instalace"){r in
                    if let reason=installationRestriction(r) {Text(reason).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).help(reason)} else if (role=="A" ? r.b : r.a)=="—" {Button("Nainstalovat na druhém počítači"){m.offerInstallation(r)}.buttonStyle(.borderless).disabled(m.transferBusy)}
                }.width(210)
                TableColumn("Sledování"){r in
                    Button(m.tab==2 ? "Obnovit":"Ignorovat"){m.ignore(r.id)}.buttonStyle(.borderless)
                }.width(90)
            }
            Text("Pomlčka označuje chybějící aplikaci. Ignorování skryje řádek na tomto Macu a nemění přenos dat.").font(.caption).foregroundStyle(.secondary)
        }
    }
    var systemPanel:some View {
        VStack(alignment:.leading,spacing:10){
            HStack {
                Text(m.batteryRunning ? "Baterie BT běží":"Baterie BT").bold()
                Button("Spustit"){m.configureBattery(login:false)}.disabled(m.batteryRunning)
                Button(m.batteryLogin ? "Vypnout start po přihlášení":"Spouštět po přihlášení"){m.configureBattery(login:true)}
                Button("Zpřístupnění"){NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)}
            }.onAppear{m.inspectBattery()}.onReceive(Timer.publish(every:5,on:.main,in:.common).autoconnect()){_ in m.inspectBattery()}
            HStack {
                Toggle("Dock · \(m.names.0) → \(m.names.1)",isOn:$m.dockEnabled)
                    .onChange(of:m.dockEnabled){on in prefs.set(on,forKey:"dockSync");m.refresh()}
                if m.dockEnabled {Text(m.dockStatus).font(.caption)}
            }
            Spacer()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
