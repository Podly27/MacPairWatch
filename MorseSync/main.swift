import Foundation
let fm=FileManager.default
let args=CommandLine.arguments
let mania="net.countrymania.morse",scope="com.whitewhalesoft.MorseCodeAudioDecoder"
typealias Dict=[String:Any]
let allowed:[String:Set<String>]=[mania:["flutter.last_level_type","flutter.is_beginner","flutter.last_mistakes","flutter.last_level_id"],scope:["practice.beginnerLearning.completed.v1","practice.coach.kochProgress.v1","practice.today.progress.v1","practice.spacedReview.v1"]]
func selected(_ dict:Dict,_ id:String)->Dict {
 dict.filter { key,value in
  if id==mania && key.range(of:"^flutter[.]level_done_[a-zA-Z0-9_]{1,48}$",options:.regularExpression) != nil {return value is Bool}
  guard allowed[id]!.contains(key) else{return false}
  if id==scope {return key.contains("completed") ? value is Bool : value is Data}
  return key=="flutter.is_beginner" ? value is Bool : value is String
 }
}
func requireOK(_ ok:Bool)throws { if !ok {throw NSError(domain:"Practice",code:1)} }
func read(_ url:URL)throws->Dict {
 let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
 try requireOK(info.isRegularFile==true && info.isSymbolicLink != true && (info.fileSize ?? 0)<25000000)
 guard let d=try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as? Dict else{throw NSError(domain:"Practice",code:2)}
 return d
}
func pack(_ d:Dict)throws->Data {try PropertyListSerialization.data(fromPropertyList:d,format:.binary,options:0)}
import AppKit
import CryptoKit
umask(0o077)
#if FIXTURE
guard args.count==4 && args[1]=="--fixture" else {exit(2)}
let test=true
#else
let test=false
#endif
let home=test ? URL(fileURLWithPath:args[2]).resolvingSymlinksInPath() : fm.homeDirectoryForCurrentUser
let base=home.appendingPathComponent("Library/Application Support/MacPairWatch")
let root=base.appendingPathComponent("Trenink")
let export=home.appendingPathComponent("MacPairWatch-Export/Trenink-Auto.json")
let role=test ? args[3] : (UserDefaults(suiteName:"local.macpairwatch.monitor")?.string(forKey:"role") ?? "")
guard ["A","B"].contains(role) else{exit(2)}
let other=role=="A" ? "B":"A"
let incoming=base.appendingPathComponent("Příchozí/MorseMania/Poslední-"+other+".json")
struct Rev:Codable {let uuid:UUID;let parents:[UUID];let body:Data}
struct Packet:Codable {let practice2:String;var items:[String:Rev]}
let encoder=JSONEncoder()
encoder.outputFormatting=[.sortedKeys]
func resolve(_ id:String)->[URL] {
 let folders=home.appendingPathComponent("Library/Containers")
 let names=(try? fm.contentsOfDirectory(atPath:folders.path)) ?? []
 return names.filter{$0==id || (id==mania && UUID(uuidString:$0) != nil)}.compactMap{ name in
  let url=folders.appendingPathComponent(name+"/Data/Library/Preferences/"+id+".plist")
  guard url.resolvingSymlinksInPath().path==url.path,fm.fileExists(atPath:url.path) else{return nil}
  return url
 }
}
let sources=Dictionary(uniqueKeysWithValues:[mania,scope].map{ ($0,resolve($0)) })
func file(_ id:String)->URL{sources[id]!.first!}
func same(_ a:Dict,_ b:Dict)->Bool{NSDictionary(dictionary:a).isEqual(to:b)}
func decode(_ r:Rev,_ id:String)throws->Dict {
 guard let d=try PropertyListSerialization.propertyList(from:r.body,format:nil) as? Dict,!d.isEmpty,selected(d,id).count==d.count,r.parents.count<=256,!r.parents.contains(r.uuid) else{throw NSError(domain:"Format",code:1)}
 return d
}
func closed(_ id:String)->Bool {test || NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty}
func save(_ data:Data,_ u:URL)throws {
 try fm.createDirectory(at:u.deletingLastPathComponent(),withIntermediateDirectories:true)
 if (try? Data(contentsOf:u)) != data {try data.write(to:u,options:.atomic)}
}
func backup(_ data:Data,_ id:String)throws{
 let hash=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
 let u=root.appendingPathComponent("Zalohy/"+id+"/"+hash+".plist")
 try save(data,u)
 try requireOK(try Data(contentsOf:u)==data)
}
func install(_ old:Dict,_ next:Dict,_ id:String)throws {
 let u=file(id),domain=u.deletingPathExtension().path as CFString
 try backup(try pack(selected(old,id)),id)
 let keys=Set(selected(old,id).keys).union(next.keys)
 try requireOK(CFPreferencesAppSynchronize(domain))
 for k in keys {
  let cached=CFPreferencesCopyAppValue(k as CFString,domain)
  try requireOK(same(["x":cached ?? NSNull()],["x":old[k] ?? NSNull()]))
 }
 let current=try read(u)
 try requireOK(same(old,current) && closed(id))
 let removed=Array(keys.subtracting(next.keys))
 CFPreferencesSetMultiple(next as CFDictionary,removed as CFArray,domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)
 try requireOK(CFPreferencesSynchronize(domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost))
 let after=try read(u)
 try requireOK(same(selected(after,id),next))
}
var access=[URL]()
func permissions(){
 _=NSApplication.shared
 NSApp.setActivationPolicy(.accessory)
 for id in [mania,scope] {
  guard sources[id]?.count==1 else{continue}
  let dir=file(id).deletingLastPathComponent()
  let bookmark=root.appendingPathComponent(id+".bookmark")
  var stale=false
  if let b=try? Data(contentsOf:bookmark),let u=try? URL(resolvingBookmarkData:b,options:[.withoutUI,.withSecurityScope],relativeTo:nil,bookmarkDataIsStale:&stale),u.path==dir.path,u.startAccessingSecurityScopedResource(){
   access.append(u)
   if (try? read(file(id))) != nil {continue}
  }
  if (try? read(file(id))) != nil {continue}
  if fm.fileExists(atPath:root.appendingPathComponent(id+".asked3").path) {continue}
  let panel=NSOpenPanel()
  panel.canChooseDirectories=true
  panel.canChooseFiles=false
  panel.canCreateDirectories=false
  panel.allowsMultipleSelection=false
  panel.directoryURL=dir
  panel.prompt="Povolit Preferences"
  panel.message="Vyber pouze složku Preferences aplikace "+(id==mania ? "MorseMania":"MorseScope")+" pro čtení a zápis postupu."
  NSApp.activate(ignoringOtherApps:true)
  guard panel.runModal() == .OK,let u=panel.url,u.path==dir.path else{continue}
  try? save(Data(),root.appendingPathComponent(id+".asked3"))
  if u.startAccessingSecurityScopedResource(){access.append(u)}
  if let b=try? u.bookmarkData(options:.withSecurityScope,includingResourceValuesForKeys:nil,relativeTo:nil){try? save(b,bookmark)}
 }
}

var last=[String:Date]()
func work(_ id:String,_ peer:Rev?,_ local:inout Rev?)throws->String {
 let primary=id==mania ? "B":"A"
 if !closed(id){last[id]=Date();return "otevřeno"}
 if !test && Date().timeIntervalSince(last[id] ?? .distantPast)<10{return "čekám po ukončení"}
 guard sources[id]?.count==1,resolve(id)==sources[id] else{return "soubor chybí nebo existuje více kopií"}
 let u=file(id)
 guard u.resolvingSymlinksInPath().path==u.path else{return "neplatná cesta"}
 let full=try read(u),d=selected(full,id)
 if full.keys.contains(where:{key in (allowed[id]!.contains(key) || (id==mania && key.hasPrefix("flutter.level_done_"))) && d[key]==nil}) {return "neznámý formát"}
 if local==nil && role != primary {
  guard let r=peer else{return "čekám na první verzi "+primary}
  let source=try decode(r,id)
  if !same(d,source){try install(full,source,id)}
  local=r;return "převzato "+r.uuid.uuidString.prefix(8)
 }
 guard !d.isEmpty else{return "chybí postup"}
 if let l=local {
  if !same(d,try decode(l,id)){
   try backup(l.body,id)
   local=Rev(uuid:UUID(),parents:Array(([l.uuid]+l.parents).prefix(256)),body:try pack(d))
  }
 } else {local=Rev(uuid:UUID(),parents:[],body:try pack(d))}
 guard let l=local,let r=peer else{return "odesílám první verzi"}
 let source=try decode(r,id)
 if l.uuid==r.uuid {try requireOK(same(d,source));return "shoda "+l.uuid.uuidString.prefix(8)}
 if l.parents.contains(r.uuid){return "čekám na potvrzení"}
 if r.parents.contains(l.uuid) {
  if !same(d,source){try install(full,source,id)}
  local=r;return "převzato "+r.uuid.uuidString.prefix(8)
 }
 try backup(l.body,id);try backup(r.body,id)
 return "konflikt, obě verze v zálohách"
}
func cycle()throws {
 let state=root.appendingPathComponent("state.json")
 var mine=Packet(practice2:role,items:[:])
 if fm.fileExists(atPath:state.path){mine=try JSONDecoder().decode(Packet.self,from:Data(contentsOf:state));try requireOK(mine.practice2==role)}
 var remote:Packet?
 if fm.fileExists(atPath:incoming.path),let packet=try? JSONDecoder().decode(Packet.self,from:Data(contentsOf:incoming)),packet.practice2==other {remote=packet}
 var log=[String]()
 for id in [mania,scope] {
  do {let msg=try work(id,remote?.items[id],&mine.items[id]);log.append(id+" "+msg)}
  catch {let e=error as NSError;log.append(id+" chyba "+e.domain+" "+String(e.code))}
 }
 let data=try encoder.encode(mine)
 try save(data,state)
 if !mine.items.isEmpty {try save(data,export)}
 let msg=log.joined(separator:"\n")+"\n"
 try save(Data(msg.utf8),root.appendingPathComponent("stav.txt"))
 if test{print(msg,terminator:"")}
}
do {
 try fm.createDirectory(at:root,withIntermediateDirectories:true)
 let fd=open(root.appendingPathComponent("lock").path,O_CREAT|O_RDWR,0o600)
 guard fd>=0,flock(fd,LOCK_EX|LOCK_NB)==0 else{exit(3)}
 if !test { permissions() }
 repeat {
  do{try cycle()}catch{if test{throw error};try? save(Data("Chyba stavu nebo exportu\n".utf8),root.appendingPathComponent("stav.txt"))}
  if test{break}
  RunLoop.current.run(until:Date().addingTimeInterval(15))
 }while true
}catch{exit(1)}
