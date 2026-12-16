import Foundation
import CryptoKit
import SQLite3
let fm=FileManager.default
let args=CommandLine.arguments
let root=URL(fileURLWithPath:args[1]).resolvingSymlinksInPath()
let role=args[2],other=role=="A" ? "B":"A"
let home=root.appendingPathComponent(role)
let testLog=role=="A" ? defaultLog : defaultLog.deletingLastPathComponent().appendingPathComponent("logbook2.sqlite")
let cloud=root.appendingPathComponent("cloud")
let prefs=UserDefaults(suiteName:"local.test."+UUID().uuidString)!
prefs.register(defaults:["autoKAP":true,"enabled":["0"]])
func inbox(_ i:Int)->URL {storage.appendingPathComponent("inbox/\(i)")}
let sent=root.appendingPathComponent("from-"+role)
let received=root.appendingPathComponent("from-"+other)
func execute(_ sql:String)throws {
    var db:OpaquePointer?
    guard sqlite3_open(testLog.path,&db)==SQLITE_OK else { throw Problem("Can't open fixture") }
    defer {sqlite3_close(db)}
    // Test fixture only: model a clean shutdown that checkpoints its WAL.
    var persist:Int32=0
    sqlite3_file_control(db,"main",SQLITE_FCNTL_PERSIST_WAL,&persist)
    guard sqlite3_exec(db,sql,nil,nil,nil)==SQLITE_OK else {throw Problem("SQL error")}
}
func insert(_ number:Int)throws {
    try execute("INSERT INTO qso(timeUtc,band,mode,call,locator,rstSent,rstRcvd,qsoNr) VALUES ('TEST','TEST','TEST','TEST','TEST','TEST','TEST',\(number))")
}
func check(_ expected:Int)throws {
    var db:OpaquePointer?,s:OpaquePointer?
    defer {sqlite3_finalize(s);sqlite3_close(db)}
    precondition(sqlite3_open_v2(testLog.absoluteString+"?immutable=1",&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_URI,nil)==SQLITE_OK)
    precondition(sqlite3_prepare_v2(db,"SELECT count(*) FROM qso",-1,&s,nil)==SQLITE_OK)
    precondition(sqlite3_step(s)==SQLITE_ROW && sqlite3_column_int(s,0)==expected)
}
func send()throws{
    let (data,rev,_)=try reconcile(testLog)
    let packet=Envelope(sender:role,index:0,date:Date(),payload:data,ext:"sqlite",parents:rev.parents)
    try atomic(packet.seal(pairKey()),sent)
}
func take()throws->String {
    let packet=try Envelope.read(Data(contentsOf:received),pairKey(),from:other)
    let rev=LogRevision(hash:digest(packet.payload),parents:packet.parents!)
    try atomic(packet.payload,inbox(0).appendingPathComponent(rev.hash+".sqlite"))
    try atomic(JSONEncoder().encode(rev),pendingLog)
    let (_,_,message)=try reconcile(testLog)
    print(other+" → "+role,message)
    return message
}
func run()throws{
    switch args[3] {
    case "setup":
        try fm.createDirectory(at:cloud,withIntermediateDirectories:true)
        try fm.createDirectory(at:testLog.deletingLastPathComponent(),withIntermediateDirectories:true)
        let empty=root.appendingPathComponent("empty.sqlite")
        if role=="A" {
            if args.count>4 && !args[4].isEmpty {
                try fm.copyItem(at:URL(fileURLWithPath:args[4]),to:testLog)
            } else {
                try execute("CREATE TABLE qso(id INTEGER PRIMARY KEY,timeUtc TEXT,band TEXT,mode TEXT,call TEXT,locator TEXT,rstSent TEXT,rstRcvd TEXT,qsoNr INTEGER)")
            }
            try fm.copyItem(at:testLog,to:empty)
        } else {try fm.copyItem(at:empty,to:testLog)}
        if role=="B" {
            let config=testLog.deletingLastPathComponent().appendingPathComponent("config.json")
            try JSONEncoder().encode(["logBookDbPath":testLog.path]).write(to:config)
            precondition(!matchesConfig(defaultLog))
        }
        try check(0)
        _=try pairKey()
        _=try reconcile(testLog)
    case "qson":
        let test=Data(#"{"test":"transport only","qsos":[]}"#.utf8)
        let source=home.appendingPathComponent("PoLo.qson")
        try atomic(test,source)
        let packet=Envelope(sender:role,index:2,date:Date(),payload:try snapshotFile(source),ext:safeExtension(source.pathExtension))
        try atomic(packet.seal(pairKey()),sent)
    case "checkQson":
        let packet=try Envelope.read(Data(contentsOf:received),pairKey(),from:other)
        precondition(packet.index==2 && packet.ext=="qson")
        let file=inbox(2).appendingPathComponent("received.qson")
        try atomic(packet.payload,file)
        let original=try Data(contentsOf:root.appendingPathComponent(other+"/PoLo.qson"))
        let copy=try Data(contentsOf:file)
        precondition(copy==original)
        print(other+" → "+role,"QSON transport OK")
    case "seed": try insert(1);try send()
    case "forward": _=try take();try check(1);try insert(2);try send()
    case "reverse": _=try take();try check(2);try send()
    case "compare":
        let value=try take()
        precondition(value=="Deníky se shodují")
        try check(2)
    case "fork":try insert(role=="A" ? 3:4);try send()
    case "conflict":
        let original=try Data(contentsOf:testLog)
        let value=try take()
        let after=try Data(contentsOf:testLog)
        precondition(value.contains("Konflikt") && original==after)
        let saved=try Data(contentsOf:storage.appendingPathComponent("KAPLog/Zálohy/"+digest(original)+".sqlite"))
        precondition(saved==original)
        try check(3)
    default: fatalError()
    }
}
do { try run() } catch {print(error.localizedDescription);exit(1)}
