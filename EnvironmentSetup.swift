import Foundation

struct CrossOverInstall:Identifiable,Sendable,Hashable {
    var app:URL
    var id:String{app.path}
    var name:String{app.deletingPathExtension().lastPathComponent}
    var bin:URL{app.appendingPathComponent("Contents/SharedSupport/CrossOver/bin")}
    var wine:URL{bin.appendingPathComponent("wine")}
    var bottleTool:URL{bin.appendingPathComponent("cxbottle")}
    var valid:Bool{wine.exists && bottleTool.exists}
}
struct BottleInfo:Identifiable,Sendable,Hashable {
    var url:URL;var is64Bit:Bool;var steam:URL?
    var id:String{url.lastPathComponent}
    var name:String{url.lastPathComponent}
}
struct RuntimeSelection:Codable,Sendable,Equatable {
    var crossoverPath:String
    var bottleName:String
    var setupCompleted:Bool=false
}
struct RuntimeEnvironment {
    static var home:URL{FileManager.default.homeDirectoryForCurrentUser}
    static var support:URL{home.appendingPathComponent("Library/Application Support/Manker")}
    static func bottleRoot(home:URL=home)->URL{home.appendingPathComponent("Library/Application Support/CrossOver/Bottles")}
    static func validBottleName(_ name:String)->Bool{!name.isEmpty && name != "." && name != ".." && name.lowercased() != "default" && !name.contains("/") && !name.contains("\\") && !name.contains(":") && !name.contains(where:{$0.isNewline || $0.asciiValue.map{$0<32} == true})}
    static func installations(home:URL=home,systemApps:URL=URL(fileURLWithPath:"/Applications"),extra:[URL]=[])->[CrossOverInstall] {
        let roots=[systemApps,home.appendingPathComponent("Applications")]
        let candidates=extra+roots.flatMap{root in ["CrossOver Preview.app","CrossOver.app"].map{root.appendingPathComponent($0)}}
        var seen=Set<String>()
        return candidates.map{CrossOverInstall(app:$0.standardizedFileURL)}.filter{$0.valid && seen.insert($0.id).inserted}
    }
    static func steamEXE(in bottle:URL)->URL? {
        ["drive_c/Program Files (x86)/Steam/steam.exe","drive_c/Program Files/Steam/steam.exe"].map{bottle.appendingPathComponent($0)}.first{$0.exists}
    }
    static func validBottle(_ url:URL)->Bool{url.appendingPathComponent("cxbottle.conf").exists && url.appendingPathComponent("drive_c").exists}
    static func is64BitBottle(_ url:URL)->Bool {
        let config=(try? String(contentsOf:url.appendingPathComponent("cxbottle.conf"),encoding:.utf8)) ?? ""
        return validBottle(url) && (config.contains("win64") || config.contains("_64"))
    }
    static func bottles(home:URL=home)->[BottleInfo] {
        let dirs=(try? FileManager.default.contentsOfDirectory(at:bottleRoot(home:home),includingPropertiesForKeys:nil,options:[.skipsHiddenFiles])) ?? []
        return dirs.filter{validBottle($0) && validBottleName($0.lastPathComponent)}.map{u in
            let config=(try? String(contentsOf:u.appendingPathComponent("cxbottle.conf"),encoding:.utf8)) ?? ""
            return BottleInfo(url:u,is64Bit:config.contains("win64") || config.contains("_64"),steam:steamEXE(in:u))
        }.sorted{$0.name.localizedStandardCompare($1.name) == .orderedAscending}
    }
    static func selection(home:URL=home)->RuntimeSelection?{
        let u=home.appendingPathComponent("Library/Application Support/Manker/runtime.json")
        guard let b=try? Data(contentsOf:u) else{return nil};return try? JSONDecoder().decode(RuntimeSelection.self,from:b)
    }
    static func resolve(home:URL=home,systemApps:URL=URL(fileURLWithPath:"/Applications"))->AppPaths {
        let selection=selection(home:home)
        let chosen=selection.map{CrossOverInstall(app:URL(fileURLWithPath:$0.crossoverPath))}
        let app=(chosen?.valid==true ? chosen:nil) ?? installations(home:home,systemApps:systemApps).first
        let root=bottleRoot(home:home)
        let name:String
        if let selected=selection?.bottleName,validBottleName(selected){name=selected}
        else{name=["AnkerGames","Manker"].first{validBottle(root.appendingPathComponent($0))} ?? "Manker"}
        return AppPaths(bottle:root.appendingPathComponent(name),wine:app?.wine ?? systemApps.appendingPathComponent("CrossOver.app/Contents/SharedSupport/CrossOver/bin/wine"),support:home.appendingPathComponent("Library/Application Support/Manker"))
    }
    static func save(_ selection:RuntimeSelection,home:URL=home)throws {
        guard validBottleName(selection.bottleName),CrossOverInstall(app:URL(fileURLWithPath:selection.crossoverPath)).valid else{throw HelperError.message("Select a valid CrossOver app and bottle name.")}
        let folder=home.appendingPathComponent("Library/Application Support/Manker");try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let e=JSONEncoder();e.outputFormatting=[.prettyPrinted,.sortedKeys];try e.encode(selection).write(to:folder.appendingPathComponent("runtime.json"),options:.atomic)
    }
    static func createBottle(_ name:String,using app:CrossOverInstall,home:URL=home,runner:any CommandRunning=NativeRunner())throws->URL {
        guard app.valid,validBottleName(name) else{throw HelperError.message("CrossOver or the bottle name is invalid.")}
        let target=bottleRoot(home:home).appendingPathComponent(name)
        guard !target.exists else{throw HelperError.message("A bottle named \(name) already exists. Select it from the list; nothing was overwritten.")}
        let result=try runner.run(app.bottleTool,["--bottle",name,"--create","--template","win10_64","--description","Manker game library","--install"],log:nil)
        guard result.status==0,validBottle(target) else{throw HelperError.message("CrossOver couldn’t finish creating the bottle. Open CrossOver to complete its trial or activation, then check again. Any partial bottle was kept for inspection.")}
        try FileManager.default.createDirectory(at:target.appendingPathComponent("drive_c/Games"),withIntermediateDirectories:true)
        return target
    }
    static let steamInstallerURL=URL(string:"https://cdn.fastly.steamstatic.com/client/installer/SteamSetup.exe")!
    static func downloadSteam(to support:URL) async throws->URL {
        var request=URLRequest(url:steamInstallerURL);request.timeoutInterval=120
        let (bytes,response)=try await URLSession.shared.data(for:request)
        guard let http=response as? HTTPURLResponse,http.statusCode==200,bytes.starts(with:[0x4d,0x5a]),bytes.count>100_000,bytes.count<30_000_000 else{throw HelperError.message("Steam’s official installer download failed. Check your connection and retry.")}
        let file=support.appendingPathComponent("Installers/SteamSetup.exe");try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true);try bytes.write(to:file,options:.atomic);return file
    }
}
