import SwiftUI
import CryptoKit

private let batteryID = "cz.local.bateriebt"
private let loginFile = home.appendingPathComponent("Library/LaunchAgents/local.macpairwatch.battery-login.plist")
private let releaseKey = "XnGezxMkJup1SiLv4c0t/tYeAnDVeKSxhfwhkVQZRgg="
private let repository = "Podly27/MacPairWatch"
private struct Release: Decodable { let tag_name: String }

func verifyUpdate(_ zip: Data, signature: Data) throws {
    let key = try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:releaseKey)!)
    guard key.isValidSignature(signature,for:zip) else {throw Problem("Podpis aktualizace nesouhlasí.")}
}

private func runUtility(_ tool:String,_ arguments:[String])throws {
    let process=Process()
    process.executableURL=URL(fileURLWithPath:tool)
    process.arguments=arguments
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus==0 else {throw Problem("Selhala kontrola nebo instalace balíčku.")}
}

extension Dashboard {
    func inspectBattery(){
        batteryRunning = !NSRunningApplication.runningApplications(withBundleIdentifier:batteryID).isEmpty
        batteryLogin = fm.fileExists(atPath:loginFile.path)
    }
    func configureBattery(login:Bool){
        do {
            if login && batteryLogin {
                let job="gui/\(getuid())/local.macpairwatch.battery-login"
                try? runUtility("/bin/launchctl",["bootout",job])
                try fm.removeItem(at:loginFile)
            } else {
                let app=URL(fileURLWithPath:"/Applications/Baterie BT.app")
                guard Bundle(url:app)?.bundleIdentifier==batteryID else {throw Problem("Chybí /Applications/Baterie BT.app.")}
                if login {
                    let plist:[String:Any]=["Label":"local.macpairwatch.battery-login","ProgramArguments":["/usr/bin/open","-g",app.path],"RunAtLoad":true]
                    try atomic(PropertyListSerialization.data(fromPropertyList:plist,format:.xml,options:0),loginFile)
                }
                guard NSWorkspace.shared.open(app) else {throw Problem("Spuštění Baterie BT selhalo.")}
            }
            inspectBattery()
        }catch{self.error=error.localizedDescription}
    }

    @MainActor func checkRelease() async {
        guard !checking else{return}
        checking=true
        defer{checking=false}
        do {
            updateStatus="Kontroluji vydání…"
            let endpoint=URL(string:"https://api.github.com/repos/"+repository+"/releases/latest")!
            let (metadata,response)=try await URLSession.shared.data(from:endpoint)
            guard (response as? HTTPURLResponse)?.statusCode==200 else{throw Problem("GitHub je nedostupný.")}
            let tag=try JSONDecoder().decode(Release.self,from:metadata).tag_name
            guard tag.range(of:"^v[0-9]+[.][0-9]+[.][0-9]+$",options:.regularExpression) != nil else {throw Problem("Neznámá verze.")}
            let version=String(tag.dropFirst())
            let current=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
            guard version.compare(current,options:.numeric) == .orderedDescending else {updateStatus="Máte aktuální verzi "+current;return}
            let alert=NSAlert()
            alert.messageText="Nainstalovat MacPairWatch "+version+"?"
            alert.informativeText="Aplikace se po záloze restartuje."
            alert.addButton(withTitle:"Aktualizovat")
            alert.addButton(withTitle:"Později")
            guard alert.runModal() == .alertFirstButtonReturn else {updateStatus="K dispozici je "+version;return}
            updateStatus="Stahuji a ověřuji…"
            let base="https://github.com/"+repository+"/releases/download/"+tag+"/MacPairWatch-arm64.zip"
            let (zip,_)=try await URLSession.shared.data(from:URL(string:base)!)
            let (signature,_)=try await URLSession.shared.data(from:URL(string:base+".sig")!)
            try verifyUpdate(zip,signature:signature)
            let target=home.appendingPathComponent("Applications/MacPairWatch.app")
            guard Bundle.main.bundleURL.path==target.path,role=="A" || role=="B" else {throw Problem("Aktualizaci spusťte z ~/Applications.")}
            let job="gui/\(getuid())/local.macpairwatch.monitor"
            try runUtility("/bin/launchctl",["print",job])
            let folder=storage.appendingPathComponent(UUID().uuidString)
            try fm.createDirectory(at:folder,withIntermediateDirectories:true)
            defer{try? fm.removeItem(at:folder)}
            let file=folder.appendingPathComponent("update.zip")
            try zip.write(to:file)
            try runUtility("/usr/bin/ditto",["-x","-k",file.path,folder.path])
            let app=folder.appendingPathComponent("MacPairWatch.app")
            try runUtility("/usr/bin/codesign",["--verify","--strict",app.path])
            guard let bundle=Bundle(url:app),bundle.bundleIdentifier==Bundle.main.bundleIdentifier,
                  bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String==version,
                  let executable=bundle.executableURL else {throw Problem("Balíček neodpovídá vydání.")}
            try runUtility(executable.path,["--test"])
            let backup=storage.appendingPathComponent("Updates/"+UUID().uuidString+"/MacPairWatch.app")
            try fm.createDirectory(at:backup.deletingLastPathComponent(),withIntermediateDirectories:true)
            try fm.moveItem(at:target,to:backup)
            do {
                try fm.moveItem(at:app,to:target)
                try runUtility("/bin/launchctl",["kickstart","-k",job])
            } catch {
                if fm.fileExists(atPath:target.path){try fm.moveItem(at:target,to:app)}
                try fm.moveItem(at:backup,to:target)
                throw error
            }
        }catch{updateStatus=error.localizedDescription}
    }
}
