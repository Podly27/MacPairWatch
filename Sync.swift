import Foundation
import CryptoKit
import MultipeerConnectivity
import SQLite3

let storage = home.appendingPathComponent("Library/Application Support/MacPairWatch")
let profiles = ["KAPLog","RUMlogNG","Ham2K PoLo","MorseMania","MorseScope"]
func safeExtension(_ text:String?)->String{
    let ext=text?.lowercased() ?? ""
    return ["qson","adi","adif","csv","json","sqlite","sqlite3","db","rlog","rlogx","txt","log","xml","zip","wav","mp3","m4a","cbr","edi"].contains(ext) ? ext : "dat"
}
let maxBytes = 25 * 1024 * 1024
struct Problem: LocalizedError {
    let errorDescription:String?
    init(_ msg:String){errorDescription=msg}
}
func digest(_ data:Data)->String { SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined() }
func atomic(_ data:Data,_ url:URL) throws {
    try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
    try data.write(to:url,options:.atomic)
}
func pairKey() throws -> SymmetricKey {
    let local = storage.appendingPathComponent("pair.key")
    let shared = cloud.appendingPathComponent("Pair-v2.key")
    let fallback = cloud.appendingPathComponent("MacBookPair-v2.bin")
    if !fm.fileExists(atPath:local.path) {
        var selected:Data?
        for url in [fallback,shared] {
            if let bytes=try? Data(contentsOf:url),bytes.count==32 {selected=bytes;break}
            try? fm.startDownloadingUbiquitousItem(at:url)
        }
        if selected==nil && role=="A" && !fm.fileExists(atPath:shared.path) && !fm.fileExists(atPath:fallback.path) {
            let bytes=SymmetricKey(size:.bits256).withUnsafeBytes{Data($0)}
            try bytes.write(to:fallback,options:.withoutOverwriting)
            selected=bytes
        }
        guard let bytes=selected else {throw Problem("Čekám na stažení párovacího klíče z iCloudu.")}
        try atomic(bytes,local)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:local.path)
    }
    let bytes = try Data(contentsOf:local)
    guard bytes.count==32 else {throw Problem("Neplatný párovací klíč")}
    return SymmetricKey(data:bytes)
}
struct Envelope:Codable {
    let sender:String
    let index:Int
    let date:Date
    let payload:Data
    var ext:String? = nil
    var receipt:String? = nil
    var parents:[String]? = nil
    func seal(_ key:SymmetricKey)throws->Data {
        try AES.GCM.seal(JSONEncoder().encode(self),using:key).combined!
    }
    static func read(_ bytes:Data,_ key:SymmetricKey,from:String)throws->Envelope{
        guard bytes.count < 38*1024*1024 else {throw Problem("Příliš velká zpráva")}
        let value = try JSONDecoder().decode(Self.self,from:AES.GCM.open(AES.GCM.SealedBox(combined:bytes),using:key))
        guard value.sender==from, (-1..<profiles.count).contains(value.index),value.payload.count<=maxBytes,value.date.timeIntervalSinceNow<300 else {throw Problem("Neplatná zpráva")}
        return value
    }
}
func snapshotFile(_ source:URL)throws->Data {
    let info = try source.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey])
    guard info.isRegularFile==true,info.isSymbolicLink != true,(info.fileSize ?? 0)<=maxBytes else {throw Problem("Vyber běžný soubor do 25 MB.")}
    let f = try FileHandle(forReadingFrom:source)
    defer { try? f.close() }
    let header = try f.read(upToCount:16)
    if header != Data("SQLite format 3\0".utf8) {return try Data(contentsOf:source)}
    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:temp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    defer {try? fm.removeItem(at:temp)}
    let dest=temp.appendingPathComponent("copy.sqlite")
    func hasJournal()->Bool {
        ["-wal","-shm","-journal"].contains {fm.fileExists(atPath:source.path+$0)}
    }
    // A closed WAL database may not allow read-only access without its sidecars.
    // Validate a stable private copy, never open the live source as immutable.
    if !hasJournal() {
        let bytes=try Data(contentsOf:source)
        guard !hasJournal(),try Data(contentsOf:source)==bytes,!hasJournal() else {
            throw Problem("Deník se změnil, opakuji při další kontrole.")
        }
        try bytes.write(to:dest)
    } else {
        try backupSQLite(source,dest)
    }
    return try checkedSQLite(dest)
}
func backupSQLite(_ source:URL,_ dest:URL)throws {
    var db:OpaquePointer?, out:OpaquePointer?
    defer {sqlite3_close(db);sqlite3_close(out)}
    guard sqlite3_open_v2(source.path,&db,SQLITE_OPEN_READONLY,nil)==SQLITE_OK,
          sqlite3_open(dest.path,&out)==SQLITE_OK,let b=sqlite3_backup_init(out,"main",db,"main") else {throw Problem("Databázi nelze otevřít.")}
    let result=sqlite3_backup_step(b,-1)
    let done=sqlite3_backup_finish(b)
    guard result==SQLITE_DONE,done==SQLITE_OK else {throw Problem("Záloha SQLite selhala (\(result)/\(done)).")}
}
func checkedSQLite(_ dest:URL)throws->Data {
    var db:OpaquePointer?,stmt:OpaquePointer?
    defer {sqlite3_finalize(stmt);sqlite3_close(db)}
    guard sqlite3_open_v2(dest.absoluteString+"?immutable=1",&db,SQLITE_OPEN_READONLY | SQLITE_OPEN_URI,nil)==SQLITE_OK,
          sqlite3_prepare_v2(db,"PRAGMA quick_check",-1,&stmt,nil)==SQLITE_OK,
          sqlite3_step(stmt)==SQLITE_ROW,let text=sqlite3_column_text(stmt,0),String(cString:text)=="ok",
          sqlite3_step(stmt)==SQLITE_DONE else {throw Problem("Kopie neprošla kontrolou SQLite.")}
    return try Data(contentsOf:dest)
}
final class Nearby:NSObject,MCSessionDelegate,MCNearbyServiceAdvertiserDelegate,MCNearbyServiceBrowserDelegate {
    let me=MCPeerID(displayName:"Mac "+role)
    let service="macpairwatch"
    let token:String
    lazy var session=MCSession(peer:me,securityIdentity:nil,encryptionPreference:.required)
    lazy var adv=MCNearbyServiceAdvertiser(peer:me,discoveryInfo:["pair":token],serviceType:service)
    lazy var browser=MCNearbyServiceBrowser(peer:me,serviceType:service)
    var receive:((Data)->Void)?
    func retry(){
        guard active,session.connectedPeers.isEmpty else {return}
        if role=="B" {browser.stopBrowsingForPeers();browser.startBrowsingForPeers()}
        else {adv.stopAdvertisingPeer();adv.startAdvertisingPeer()}
    }
    var state:((Bool)->Void)?
    var failure:((String)->Void)?
    var active=false
    func browser(_ browser:MCNearbyServiceBrowser,didNotStartBrowsingForPeers error:Error){
        DispatchQueue.main.async{self.failure?("Vyhledávání se nespustilo. "+error.localizedDescription)}
    }
    func advertiser(_ advertiser:MCNearbyServiceAdvertiser,didNotStartAdvertisingPeer error:Error){
        DispatchQueue.main.async{self.failure?("Oznamování se nespustilo. "+error.localizedDescription)}
    }
    init(_ key:SymmetricKey){
        token=String(digest(key.withUnsafeBytes{Data($0)}).prefix(24))
        super.init()
        session.delegate=self; adv.delegate=self; browser.delegate=self
    }
    func start(){
        active=true
        if role=="A" {adv.startAdvertisingPeer()} else {browser.startBrowsingForPeers()}
    }
    func stop(){active=false;adv.stopAdvertisingPeer();browser.stopBrowsingForPeers();session.disconnect()}
    func send(_ bytes:Data)throws{
        let peers=session.connectedPeers
        guard active,peers.count==1 else {throw Problem("Přímé spojení nedostupné")}
        try session.send(bytes,toPeers:peers,with:.reliable)
    }
    func browser(_ browser:MCNearbyServiceBrowser,foundPeer peerID:MCPeerID,withDiscoveryInfo info:[String:String]?){
        guard active,info?["pair"]==token,session.connectedPeers.isEmpty else {return}
        browser.invitePeer(peerID,to:session,withContext:Data(token.utf8),timeout:12)
    }
    func browser(_ browser:MCNearbyServiceBrowser,lostPeer peerID:MCPeerID){}
    func advertiser(_ advertiser:MCNearbyServiceAdvertiser,didReceiveInvitationFromPeer peerID:MCPeerID,withContext context:Data?,invitationHandler:@escaping(Bool,MCSession?)->Void){
        invitationHandler(active && session.connectedPeers.isEmpty && context==Data(token.utf8),session)
    }
    func session(_ session:MCSession,peer peerID:MCPeerID,didChange s:MCSessionState){
        DispatchQueue.main.async{self.state?(s == .connected)}
    }
    func session(_ session:MCSession,didReceive data:Data,fromPeer peerID:MCPeerID){
        DispatchQueue.main.async{if self.active {self.receive?(data)}}
    }
    func session(_ session:MCSession,didReceive stream:InputStream,withName name:String,fromPeer peerID:MCPeerID){}
    func session(_ session:MCSession,didStartReceivingResourceWithName resourceName:String,fromPeer peerID:MCPeerID,with progress:Progress){}
    func session(_ session:MCSession,didFinishReceivingResourceWithName resourceName:String,fromPeer peerID:MCPeerID,at localURL:URL?,withError error:Error?){}
}
func syncTests()throws{
    let key=SymmetricKey(size:.bits256)
    let data=Data("demo".utf8)
    let packet=try Envelope(sender:"A",index:0,date:Date(),payload:data).seal(key)
    let result=try Envelope.read(packet,key,from:"A")
    precondition(result.payload==data)
    precondition((try? Envelope.read(packet,key,from:"B"))==nil)
    precondition((try? Envelope.read(packet,SymmetricKey(size:.bits256),from:"A"))==nil)
    var broken=packet
    broken[20] ^= 1
    precondition((try? Envelope.read(broken,key,from:"A"))==nil)
    precondition(safeExtension("QSON")=="qson")
    precondition(safeExtension("../bad")=="dat" && safeExtension("ADI")=="adi")
    let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:root,withIntermediateDirectories:true)
    defer {try? fm.removeItem(at:root)}
    let dbURL=root.appendingPathComponent("test.sqlite")
    var db:OpaquePointer?
    precondition(sqlite3_open(dbURL.path,&db)==SQLITE_OK)
    defer {sqlite3_close(db)}
    precondition(sqlite3_exec(db,"PRAGMA journal_mode=WAL; CREATE TABLE test(a); INSERT INTO test VALUES(1);",nil,nil,nil)==SQLITE_OK)
    let copy=try snapshotFile(dbURL)
    let closed=root.appendingPathComponent("closed.sqlite")
    try copy.write(to:closed)
    let closedCopy=try snapshotFile(closed)
    precondition(closedCopy==copy)
    let target=root.appendingPathComponent("copy.sqlite")
    try copy.write(to:target)
    var second:OpaquePointer?
    precondition(sqlite3_open(target.path,&second)==SQLITE_OK)
    defer {sqlite3_close(second)}
    var stmt:OpaquePointer?
    precondition(sqlite3_prepare_v2(second,"SELECT a FROM test",-1,&stmt,nil)==SQLITE_OK)
    defer {sqlite3_finalize(stmt)}
    precondition(sqlite3_step(stmt)==SQLITE_ROW && sqlite3_column_int(stmt,0)==1)
}
