import Foundation
import SQLite3
import AppKit

// Reconcile only the explicitly selected, closed KAPLog database. Never replace
// unknown formats, a live WAL, or files with an unrelated revision history.
enum LogAction:Equatable {case same, accept, keep, conflict}
func decision(local:String,remote:String,localParents:[String],peerParents:[String])->LogAction {
    if local==remote {return .same}
    let ahead=peerParents.contains(local),behind=localParents.contains(remote)
    if ahead == behind {return .conflict}
    return ahead ? .accept : .keep
}
func closedJournal(_ url:URL)->Bool{
    let running=NSRunningApplication.runningApplications(withBundleIdentifier:"org.kaplog.KAPLog")
    return running.isEmpty && !["-wal","-shm","-journal"].contains{fm.fileExists(atPath:url.path+$0)}
}
func logSchema(_ url:URL)throws->String{
    var db:OpaquePointer?, stmt:OpaquePointer?
    defer{sqlite3_finalize(stmt);sqlite3_close(db)}
    guard sqlite3_open_v2(url.absoluteString+"?immutable=1",&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_URI,nil)==SQLITE_OK,
          sqlite3_prepare_v2(db,"SELECT sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%' ORDER BY name",-1,&stmt,nil)==SQLITE_OK
    else{throw Problem("Nelze načíst strukturu deníku.")}
    var fields=[String]()
    while sqlite3_step(stmt)==SQLITE_ROW {
        guard let value=sqlite3_column_text(stmt,0) else{throw Problem("Neznámé schéma.")}
        fields.append(String(cString:value))
    }
    guard fields.contains(where:{$0.contains("CREATE TABLE qso(") && $0.contains("timeUtc") && $0.contains("qsoNr")}),
          !fields.contains(where:{$0.uppercased().contains("CREATE TRIGGER")})
    else{throw Problem("Neznámý formát KAPLogu.")}
    return digest(Data(fields.joined(separator:"\n").utf8))
}
struct LogRevision:Codable{
    var hash:String
    var parents:[String]
    mutating func advance(_ next:String){
        if next==hash{return}
        parents=Array(([hash]+parents).filter{$0 != next}.prefix(128))
        hash=next
    }
}
func journalTests()throws{
    let folder=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:folder,withIntermediateDirectories:false)
    defer {try? fm.removeItem(at:folder)}
    let left=folder.appendingPathComponent("left.sqlite")
    let right=folder.appendingPathComponent("right.sqlite")
    func fixture(_ path:URL,_ sql:String)throws {
        var test:OpaquePointer?
        guard sqlite3_open(path.path,&test)==SQLITE_OK else {throw Problem("fixture")}
        defer {sqlite3_close(test)}
        guard sqlite3_exec(test,sql,nil,nil,nil)==SQLITE_OK else {throw Problem("test sql")}
    }
    try fixture(left,"CREATE TABLE qso(id INTEGER PRIMARY KEY,timeUtc TEXT,qsoNr INTEGER)")
    try fm.copyItem(at:left,to:right)
    let initial=try Data(contentsOf:left)
    try fixture(right,"INSERT INTO qso VALUES(1,'sample',1)")
    let next=try Data(contentsOf:right)
    let rev=LogRevision(hash:digest(initial),parents:[])
    var received=rev
    received.advance(digest(next))
    let backup=folder.appendingPathComponent("history")
    let blocked=try? acceptIfSafe(left,local:initial,revision:rev,otherFile:right,peer:received,backupFolder:backup){false}
    precondition(blocked==nil)
    let status=try acceptIfSafe(left,local:initial,revision:rev,otherFile:right,peer:received,backupFolder:backup){true}
    let saved=try Data(contentsOf:backup.appendingPathComponent(rev.hash+".sqlite"))
    let updated=try Data(contentsOf:left)
    precondition(status == .accept && saved==initial && updated==next)
    try fixture(left,"INSERT INTO qso VALUES(2,'local',2)")
    try fixture(right,"INSERT INTO qso VALUES(2,'peer',3)")
    let fork=try Data(contentsOf:left)
    var mine=received
    mine.advance(digest(fork))
    received.advance(digest(try Data(contentsOf:right)))
    let conflict=try acceptIfSafe(left,local:fork,revision:mine,otherFile:right,peer:received,backupFolder:backup){true}
    let untouched=try Data(contentsOf:left)
    precondition(conflict == .conflict && untouched==fork)
    var a=LogRevision(hash:"empty",parents:[])
    a.advance("one");a.advance("two")
    precondition(decision(local:"empty",remote:"two",localParents:[],peerParents:a.parents) == .accept)
    precondition(decision(local:"two",remote:"one",localParents:a.parents,peerParents:[]) == .keep)
    precondition(decision(local:"fork",remote:"two",localParents:["empty"],peerParents:a.parents) == .conflict)
    precondition(decision(local:"two",remote:"two",localParents:[],peerParents:[]) == .same)
}
let defaultLog=home.appendingPathComponent("Library/Application Support/KAPlog/logbook.sqlite")
let journalState=storage.appendingPathComponent("KAPLog/revision.json")
let pendingLog=storage.appendingPathComponent("KAPLog/peer.json")
func configuredLog()throws->URL {
    let dir=defaultLog.deletingLastPathComponent()
    let config=dir.appendingPathComponent("config.json")
    var url=defaultLog
    if fm.fileExists(atPath:config.path){
        guard let dict=try JSONSerialization.jsonObject(with:Data(contentsOf:config)) as? [String:Any] else{throw Problem("Nečitelná konfigurace KAPLogu.")}
        if let value=dict["logBookDbPath"],!(value is NSNull) {
            guard let text=value as? String else{throw Problem("Neplatná cesta deníku.")}
            if !text.isEmpty {
                let expanded=(text as NSString).expandingTildeInPath
                if expanded.hasPrefix("/") {url=URL(fileURLWithPath:expanded)}
                else if !expanded.contains("/") {url=dir.appendingPathComponent(expanded)}
                else {throw Problem("Relativní cesta s podsložkami vyžaduje kontrolu.")}
            }
        }
    }
    let final=url.standardizedFileURL
    guard final.path.hasPrefix(home.path+"/"),final.pathExtension.lowercased()=="sqlite",
          final.resolvingSymlinksInPath().path==final.path,
          !final.path.hasPrefix(storage.path+"/"),
          !final.path.hasPrefix(home.appendingPathComponent("Library/Mobile Documents").path+"/"),
          !final.path.hasPrefix(home.appendingPathComponent("Library/CloudStorage").path+"/"),
          !final.lastPathComponent.lowercased().hasPrefix("callloc") else {
        throw Problem("Zdroj není místní deník v domovské složce. Zkontroluj cestu v KAPLogu.")
    }
    return final
}
func matchesConfig(_ url:URL)->Bool{
    guard let configured=try? configuredLog() else{return false}
    return url.standardizedFileURL.path==configured.path
}
func rememberJournal(_ content:Data)throws->LogRevision{
    let hash=digest(content)
    var state=LogRevision(hash:hash,parents:[])
    if fm.fileExists(atPath:journalState.path){
        state=try JSONDecoder().decode(LogRevision.self,from:Data(contentsOf:journalState))
        if state.hash==hash{return state}
        state.advance(hash)
    }
    try atomic(JSONEncoder().encode(state),journalState)
    return state
}
func acceptIfSafe(_ url:URL,local:Data,revision:LogRevision,otherFile:URL,peer:LogRevision,backupFolder:URL,canChange:()->Bool)throws->LogAction {
    let action=decision(local:revision.hash,remote:peer.hash,localParents:revision.parents,peerParents:peer.parents)
    guard action == .accept else{return action}
    guard digest(local)==revision.hash,canChange(),
          try logSchema(url)==logSchema(otherFile) else{throw Problem("Odlišná struktura nebo otevřený deník.")}
    let data=try checkedSQLite(otherFile)
    guard digest(data)==peer.hash else{throw Problem("Přijatá kopie se změnila.")}
    try atomic(local,backupFolder.appendingPathComponent(revision.hash+".sqlite"))
    guard canChange(),try Data(contentsOf:url)==local else{throw Problem("Deník se mezitím změnil.")}
    try data.write(to:url,options:.atomic)
    return .accept
}
func reconcile(_ url:URL)throws->(Data,LogRevision,String) {
    guard matchesConfig(url),closedJournal(url) else{throw Problem("Zavři KAPLog a zkontroluj cestu k deníku.")}
    var local=try snapshotFile(url)
    var revision=try rememberJournal(local)
    var message="Čekám na společnou verzi"
    if fm.fileExists(atPath:pendingLog.path) {
        let peer=try JSONDecoder().decode(LogRevision.self,from:Data(contentsOf:pendingLog))
        guard peer.hash.count==64,peer.hash.allSatisfy({$0.isHexDigit}) else {throw Problem("Neplatná revize.")}
        let otherFile=inbox(0).appendingPathComponent(peer.hash+".sqlite")
        let folder=storage.appendingPathComponent("KAPLog/Zálohy")
        let result=try acceptIfSafe(url,local:local,revision:revision,otherFile:otherFile,peer:peer,backupFolder:folder){
            prefs.bool(forKey:"autoKAP") && (prefs.stringArray(forKey:"enabled") ?? []).contains("0") && matchesConfig(url) && closedJournal(url)
        }
        switch result {
        case .same: message="Deníky se shodují"
        case .accept:
            local=try Data(contentsOf:otherFile)
            revision=peer
            try atomic(JSONEncoder().encode(peer),journalState)
            message="Převzato se zálohou"
        case .keep: message="Místní verze je novější"
        case .conflict:
            try atomic(local,folder.appendingPathComponent(revision.hash+".sqlite"))
            message="Konflikt – obě verze zachovány"
        }
    }
    return (local,revision,message)
}
