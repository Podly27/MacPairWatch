import SwiftUI
import AppKit

let trainingRoot = storage.appendingPathComponent("Trenink")
let trainingExport = home.appendingPathComponent("MacPairWatch-Export/Trenink-Auto.json")
let trainingApps = [("MorseMania","net.countrymania.morse"),("MorseScope","com.whitewhalesoft.MorseCodeAudioDecoder")]

func trainingStatus(_ text:String, _ id:String) -> String {
    let prefix = id+" "
    guard let line = text.split(separator:"\n").first(where:{$0.hasPrefix(prefix)}) else {
        return text.hasPrefix("Chyba") ? "Chyba stavu nebo exportu" : "Čekám na kontrolu"
    }
    let raw = String(line.dropFirst(prefix.count))
    if raw.hasSuffix("Domain 257") {return "Chybí oprávnění ke složce Preferences"}
    if raw.hasSuffix("Domain 260") {return "Soubor předvoleb nebyl nalezen"}
    return raw.prefix(1).uppercased()+raw.dropFirst()
}

func trainingRunning() -> Bool {
    let fd = open(trainingRoot.appendingPathComponent("lock").path,O_RDONLY|O_NOFOLLOW)
    guard fd >= 0 else {return false}
    defer {close(fd)}
    return flock(fd,LOCK_SH|LOCK_NB) != 0 && errno == EWOULDBLOCK
}

struct MorsePanel:View {
    @ObservedObject var model:Dashboard
    private var configured:Bool {model.paths["3"] == trainingExport.path}
    private var enabled:Bool {model.enabled.contains("3")}
    private func reload(){
        model.trainingActive=trainingRunning()
        model.trainingReport=(try? String(contentsOf:trainingRoot.appendingPathComponent("stav.txt"),encoding:.utf8)) ?? ""
        for (_,id) in trainingApps {
            let folder=trainingRoot.appendingPathComponent("Zalohy/"+id)
            model.trainingBackups[id]=(try? fm.contentsOfDirectory(atPath:folder.path).filter{$0.hasSuffix(".plist")}.count) ?? 0
        }
    }
    private func line(_ name:String,_ id:String)->some View {
        let status=trainingStatus(model.trainingReport,id)
        let active = !NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty
        let ok=model.trainingActive && !active && enabled && configured && status.hasPrefix("Shoda ")
        let warning=status.hasPrefix("Konflikt") || status.hasPrefix("Chyb") || status.hasPrefix("Soubor")
        let count=model.trainingBackups[id] ?? 0
        return HStack(spacing:14){
            Image(systemName:ok ? "checkmark.circle.fill" : (warning ? "exclamationmark.triangle.fill":"clock"))
                .font(.title2).foregroundColor(ok ? .green:(warning ? .orange:.secondary))
            VStack(alignment:.leading,spacing:5){
                Text(name).font(.headline)
                Text(id==trainingApps[0].1 ? "Lekce a poslední chyby":"Kochova metoda, denní postup a opakování").font(.caption).foregroundStyle(.secondary)
            }.frame(width:270,alignment:.leading)
            Text(active ? "Čekám na ukončení aplikace" : (ok || warning ? status:"Poslední stav · "+status)).lineLimit(3).textSelection(.enabled)
            Spacer()
            Button("Zálohy (\(count))"){NSWorkspace.shared.open(trainingRoot.appendingPathComponent("Zalohy/"+id))}.disabled(count==0)
        }.padding(16).background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:12))
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14){
                HStack{
                    Text("Trénink MorseSync").font(.title3.bold())
                    Spacer()
                    Label(model.trainingActive ? "Pomocník běží":"Pomocník neběží",systemImage:model.trainingActive ? "waveform":"pause.circle").foregroundColor(model.trainingActive ? .green:.orange)
                }
                if !model.trainingActive {
                    Text("Zkontrolujte instalaci MorseSync a povolení složek Preferences. Zobrazené údaje mohou být starší.").foregroundStyle(.orange)
                }
                if !configured {
                    Text("V profilu MorseMania není nastaven Trenink-Auto.json. Pro nastavení použijte instalátor MorseSync.").foregroundStyle(.orange)
                }
                ForEach(trainingApps.indices,id:\.self){ i in line(trainingApps[i].0,trainingApps[i].1) }
                HStack{
                    Toggle("Přenášet trénink obou aplikací",isOn:Binding(get:{enabled && configured},set:{ on in
                        if on {model.enabled.insert("3")} else {model.enabled.remove("3")}
                        prefs.set(Array(model.enabled),forKey:"enabled")
                        model.sentLAN[3]=nil
                        model.refresh()
                    })).toggleStyle(.switch).disabled(!configured)
                    Spacer()
                    Button("Zkontrolovat přenos"){reload();model.sentLAN[3]=nil;model.refresh()}.disabled(model.busy || !enabled || !configured)
                    Button("Příchozí"){NSWorkspace.shared.open(inbox(3))}.disabled(!fm.fileExists(atPath:inbox(3).path))
                }
                Text(configured && enabled ? (model.status[3] ?? "Čekám na přenos")+"   ·   "+(model.incoming[3] ?? (prefs.double(forKey:"received-3") > 0 ? "Přijato "+stamp(Date(timeIntervalSince1970:prefs.double(forKey:"received-3"))) : "Bez přijaté kopie")) : "Přenos vypnutý. Pomocník stále zpracovává místní změny a již přijaté verze.").font(.callout).foregroundStyle(.secondary)
                Divider()
                Text("Před změnou Macu ukončete tréninkovou aplikaci a počkejte na stejnou revizi na obou Macích. Při konfliktu se obě verze uloží do záloh.").fixedSize(horizontal:false,vertical:true)
                Text("Zvukové soubory WAV se nastavují zvlášť v části Data aplikací.").font(.caption).foregroundStyle(.secondary)
            }.padding(4).frame(maxWidth:.infinity,alignment:.leading)
        }.onAppear{reload()}.onReceive(Timer.publish(every:5,on:.main,in:.common).autoconnect()){_ in reload()}
    }
}
