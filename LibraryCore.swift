import Foundation
import CryptoKit
import Darwin

struct AppPaths: Sendable {
    let bottle: URL
    let wine: URL
    let support: URL
    var games: URL { bottle.appendingPathComponent("drive_c/Games") }
    static var live:AppPaths{RuntimeEnvironment.resolve()}
    var bottleName:String{bottle.lastPathComponent}

    func prepareSupport() throws {
        guard support.path==RuntimeEnvironment.support.path,!support.exists else{return}
        let legacy=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Anker Game Helper")
        if legacy.exists{try FileManager.default.copyItem(at:legacy,to:support)}
    }
    func windows(_ url: URL) -> String {
        let root = bottle.appendingPathComponent("drive_c").path
        let path = url.standardizedFileURL.path
        return (path.hasPrefix(root + "/") ? "C:" + String(path.dropFirst(root.count)) : "Z:" + path).replacingOccurrences(of:"/", with:"\\")
    }
}
enum Engine: String, Codable, Sendable { case unity="Unity", unreal="Unreal", godot="Godot", unknown="Windows" }
enum DisplayMode: String, Codable, CaseIterable, Sendable { case windowed="Windowed", borderless="Borderless", fullscreen="Full screen" }
enum Graphics: String, Codable, CaseIterable, Sendable {
    case recommended="Recommended", auto="CrossOver Auto", d3dmetal="D3DMetal", dxmt="DXMT", dxvk="DXVK", wine="Wine"
    var backend: String { switch self { case .recommended,.auto:return "auto"; case .d3dmetal:return "d3dmetal";case .dxmt:return "dxmt";case .dxvk:return "dxvk";case .wine:return "wined3d" } }
}
struct GameSettings: Codable, Equatable, Sendable {
    var graphics: Graphics = .recommended
    var fullscreenGraphics: Graphics = .recommended
    var display: DisplayMode = .windowed
    var resolution: String = "Match preset"
    var quality: QualityPreset = .automatic
    var unityQualityName: String = ""
    var useScript: Bool = true
    var singleThread: Bool = false
    var manageSteam: Bool = false
    var godotRenderer: String = "Game default"
    var audioBuffer: String = "Game default"
    var extraArguments: String = ""
}
struct Location: Codable, Hashable, Sendable {
    var root: URL; var exe: URL; var launcher: URL?
    var processNames: [String]
}
struct Game: Identifiable, Codable, Sendable {
    var id: String; var title: String; var engine: Engine; var locations: [Location]
    var appID: Int?; var subtitle: String; var symbol: String
    var primary: Location { locations[0] }
    var fileNames: Set<String> { Set(locations.flatMap(\.processNames).map{$0.lowercased()}) }
    var artworkKey: String { id }
}
struct KnownGame: Sendable {
    var id:String;var title:String;var appID:Int;var subtitle:String;var symbol:String
    static func find(_ filename:String)->KnownGame? {
        let n=filename.lowercased().replacingOccurrences(of:"-win64-shipping",with:"").replacingOccurrences(of:".exe",with:"")
        switch n {
        case "yapyap": return .init(id:"yapyap",title:"YAPYAP",appID:3834090,subtitle:"A little magic. A lot of mayhem.",symbol:"sparkles")
        case "ghost janitors":return .init(id:"ghostjanitors",title:"Ghost Janitors",appID:2772990,subtitle:"The night shift has company.",symbol:"flashlight.on.fill")
        case "raccoongame":return .init(id:"dumpstergang",title:"Dumpster Gang",appID:2870790,subtitle:"Small paws. Big plans.",symbol:"pawprint.fill")
        case "copygirls":return .init(id:"finalsweek",title:"Finals Week",appID:4715160,subtitle:"Make it through the week together.",symbol:"pencil.and.scribble")
        case "machine party":return .init(id:"machineparty",title:"Machine Party",appID:4108000,subtitle:"Every round raises the stakes.",symbol:"dice.fill")
        default:return nil
        }
    }
}
struct ScanResult: Sendable { var games:[Game];var hiddenFileCount:Int;var duplicateLocations:Int }
struct LibraryScanner {
    static let excluded = Set(["engine","redist","redistributables","__redist","_commonredist","monobleedingedge","plugins","binaries.disabled",".git"])
    static func sameFile(_ a:URL?,_ b:URL)->Bool {a?.resolvingSymlinksInPath().standardizedFileURL.path == b.resolvingSymlinksInPath().standardizedFileURL.path}
    static func engine(for exe:URL)->Engine {
        let dir=exe.deletingLastPathComponent();let fm=FileManager.default
        if fm.fileExists(atPath:dir.appendingPathComponent("UnityPlayer.dll").path){return .unity}
        if fm.fileExists(atPath:exe.deletingPathExtension().appendingPathExtension("pck").path){return .godot}
        if fm.fileExists(atPath:dir.appendingPathComponent("Engine").path) || fm.fileExists(atPath:dir.appendingPathComponent(exe.deletingPathExtension().lastPathComponent+"/Binaries").path) || exe.path.lowercased().contains("/binaries/win64/"){return .unreal}
        return .unknown
    }
    static func usefulEXE(_ u:URL)->Bool {
        let n=u.lastPathComponent.lowercased()
        return u.pathExtension.lowercased()=="exe" && !["crash","unins","setup","install","vcredist","vc_redist","dxweb","dxsetup","benchmark"].contains(where:n.contains)
    }
    static func digest(_ file:URL)throws->String {
        let f=try FileHandle(forReadingFrom:file);defer{try? f.close()};var h=SHA256()
        while let b=try f.read(upToCount:1024*1024),!b.isEmpty{h.update(data:b)}
        return h.finalize().map{String(format:"%02x",$0)}.joined()
    }
    // Understand supplied launch scripts as text; never evaluate a BAT while scanning.
    static func scriptEXE(_ bat:URL)->URL? {
        guard let s=try? String(contentsOf:bat,encoding:.utf8) else{return nil}
        func setting(_ prefix:String)->String? {
            s.components(separatedBy:.newlines).map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.first{$0.lowercased().hasPrefix(prefix.lowercased())}.map{String($0.dropFirst(prefix.count).dropLast()).replacingOccurrences(of:"\\",with:"/")}
        }
        guard let d=setting("set \"GAME_DIR=%SCRIPT_DIR%\\"),let e=setting("set \"GAME_EXE=%GAME_DIR%\\") else{return nil}
        let root=bat.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
        let u=root.appendingPathComponent(d).appendingPathComponent(e).standardizedFileURL
        guard u.path.hasPrefix(root.path+"/"),FileManager.default.fileExists(atPath:u.path) else{return nil}
        return u
    }
    static func scan(_ folder:URL, rootsOnly:[URL]?=nil)throws->ScanResult {
        let fm=FileManager.default
        guard fm.fileExists(atPath:folder.path) else{return .init(games:[],hiddenFileCount:0,duplicateLocations:0)}
        let roots=try rootsOnly ?? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles]).filter{(try? $0.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true}.sorted{$0.path<$1.path}
        var grouped:[String:Game]=[:];var hidden=0
        for root in roots {
            var exes:[URL]=[],bats:[URL]=[]
            guard let en=fm.enumerator(at:root,includingPropertiesForKeys:[.isSymbolicLinkKey],options:[.skipsHiddenFiles]) else{continue}
            for case let u as URL in en {
                let n=u.lastPathComponent.lowercased()
                if excluded.contains(n) || n.hasSuffix("_data") || (try? u.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink)==true {en.skipDescendants();continue}
                if u.pathComponents.count-root.pathComponents.count>8{en.skipDescendants();continue}
                if usefulEXE(u){exes.append(u)}
                if ["bat","cmd"].contains(u.pathExtension.lowercased()),!["ankerhelper-launch.bat","manker-launch.bat"].contains(n){bats.append(u)}
            }
            let engines=exes.map{($0,engine(for:$0))}
            var main=engines.filter{$0.1 != .unknown && !$0.0.path.lowercased().contains("/binaries/")}
            if main.isEmpty {main=engines.filter{u,_ in !engines.contains{other,_ in other != u && other.deletingLastPathComponent().path.count<u.deletingLastPathComponent().path.count}}}
            for (exe,engine) in main {
                let known=KnownGame.find(exe.lastPathComponent)
                let hash=try digest(exe)
                let id=known?.id ?? "game-"+String(hash.prefix(20))
                let title=known?.title ?? exe.deletingPathExtension().lastPathComponent.replacingOccurrences(of:"-Win64-Shipping",with:"")
                let bat=bats.sorted{a,b in let aa=a.lastPathComponent.lowercased()=="run me!.bat",bb=b.lastPathComponent.lowercased()=="run me!.bat";return aa != bb ? aa:a.path<b.path}.first{sameFile(scriptEXE($0),exe)}
                let parent=exe.deletingLastPathComponent()
                let names=exes.filter{$0==exe || ($0.path.hasPrefix(parent.path+"/") && $0.lastPathComponent.lowercased().contains("shipping"))}.map(\.lastPathComponent)
                let loc=Location(root:root,exe:exe,launcher:bat,processNames:names)
                if var g=grouped[id]{if !g.locations.contains(loc){g.locations.append(loc)};grouped[id]=g}
                else {grouped[id]=Game(id:id,title:title,engine:engine,locations:[loc],appID:known?.appID,subtitle:known?.subtitle ?? "Your next session starts here.",symbol:known?.symbol ?? "gamecontroller.fill")}
            }
            hidden += max(0,exes.count+bats.count-main.count)
        }
        let games=grouped.values.map{original->Game in var g=original;g.locations.sort{a,b in if (a.launcher != nil) != (b.launcher != nil){return a.launcher != nil};return a.root.path<b.root.path};return g}.sorted{$0.title.localizedStandardCompare($1.title) == .orderedAscending}
        return .init(games:games,hiddenFileCount:hidden,duplicateLocations:games.reduce(0){$0+max(0,$1.locations.count-1)})
    }
}
struct Profiles {
    static func settings(_ g:Game)->GameSettings {
        var s=GameSettings();s.singleThread=["yapyap","ghostjanitors"].contains(g.id)
        // Steam is needed for detected Steam-integrated builds, and is only started if absent.
        s.manageSteam=g.appID != nil || g.primary.exe.deletingLastPathComponent().appendingPathComponent("steam_api64.dll").exists || g.locations.contains{loc in
            let root=loc.exe.deletingLastPathComponent()
            return (FileManager.default.enumerator(atPath:root.path)?.allObjects as? [String] ?? []).contains{$0.lowercased().hasSuffix("steam_api64.dll") && $0.components(separatedBy:"/").count<6}
        }
        return s
    }
    static func backend(_ g:Game,_ s:GameSettings)->String {
        let choice=s.display == .windowed ? s.graphics:s.fullscreenGraphics
        if choice != .recommended{return choice.backend}
        switch g.id {
        case "yapyap":return "dxmt"
        case "ghostjanitors":return s.display == .windowed ? "dxmt":"d3dmetal"
        case "dumpstergang","finalsweek":return "d3dmetal"
        default:return "auto"
        }
    }
    static func reason(_ g:Game)->String {
        switch g.id {
        case "yapyap":return "DXMT and single-threaded rendering reached responsive gameplay on this Mac."
        case "ghostjanitors":return "DXMT worked in a window. D3DMetal worked full screen. Keep single-threaded rendering on."
        case "dumpstergang":return "D3DMetal opened this Unreal game on this Mac. Multiplayer compatibility is separate."
        case "machineparty":return "This Godot game uses Vulkan directly. CrossOver’s DirectX selection does not change its Vulkan renderer."
        case "finalsweek":return "A conservative DirectX starting point for this Unreal game. Full gameplay has not been verified."
        default:return "CrossOver Auto uses CodeWeavers’ per-game database. Treat these settings as a starting point for an untested game."
        }
    }
    static func flags(_ g:Game,_ s:GameSettings)->[String] {
        let dims=QualityPresets.resolution(s).replacingOccurrences(of:" × ",with:"x").components(separatedBy:"x")
        let w=dims.first ?? "1280",h=dims.count>1 ? dims[1]:"720"
        var a:[String]=[]
        switch g.engine {
        case .unity:
            if s.display == .windowed{a=["-screen-fullscreen","0","-screen-width",w,"-screen-height",h]}
            else{a=["-screen-fullscreen","1","-window-mode",s.display == .borderless ? "borderless":"exclusive","-screen-width",w,"-screen-height",h]}
            if s.singleThread{a.append("-force-gfx-direct")}
        case .unreal:
            a=(s.display == .fullscreen ? ["-fullscreen"]:["-windowed"]+(s.display == .borderless ? ["-borderless"]:[]))+["-ResX="+w,"-ResY="+h]
        case .godot:
            a=(s.display == .windowed ? ["--windowed"]:s.display == .borderless ? ["--windowed","--maximized"]:["--fullscreen"])+["--resolution",w+"x"+h]
            if s.godotRenderer != "Game default"{a += ["--rendering-method",s.godotRenderer]}
            if s.audioBuffer != "Game default"{a += ["--audio-output-latency",s.audioBuffer.replacingOccurrences(of:" ms",with:"")]}
        case .unknown:break
        }
        return a + QualityPresets.flags(g,s)
    }
}
extension URL {var exists:Bool{FileManager.default.fileExists(atPath:path)}}
struct SavedGame: Codable, Sendable {
    var settings:GameSettings;var favorite=false;var lastPlayed:Date?;var launches=0;var selectedLocation:String?
}
struct LibraryData: Codable, Sendable {var version=2;var games:[String:SavedGame]=[:];var hidden:Set<String>=[];var preferredSelection:String?;var keepSteamReady=false;var silentSteam=true;var watchFolder:String?;var autoImport=false;var downloadSetupSeen=false;var microphoneSetupSeen=false;var lastArchiveScan:Date?;var importedArchives:[String:String]=[:];var failedArchives:[String:String]=[:]}
struct ProcessEntry: Equatable,Sendable {let image:String;let pid:Int}
struct CommandResult:Sendable{var status:Int32;var output:String}
enum HelperError:LocalizedError {
    case message(String)
    var errorDescription:String?{switch self{case .message(let s):return s}}
}
protocol CommandRunning:Sendable {func run(_ executable:URL,_ args:[String],log:URL?)throws->CommandResult}
final class NativeRunner:CommandRunning,@unchecked Sendable {
    func run(_ executable:URL,_ args:[String],log:URL?=nil)throws->CommandResult {
        let p=Process();p.executableURL=executable;p.arguments=args
        var e=ProcessInfo.processInfo.environment;e["WINEDEBUG"]="-all";p.environment=e
        // Detached Wine apps can retain inherited handles for their entire lifetime.
        // Never wait for EOF on a pipe when the request is explicitly no-wait.
        if args.contains("--no-wait") {
            var handle:FileHandle?
            if let log {try FileManager.default.createDirectory(at:log.deletingLastPathComponent(),withIntermediateDirectories:true);FileManager.default.createFile(atPath:log.path,contents:nil);handle=try FileHandle(forWritingTo:log)}
            p.standardOutput=handle ?? FileHandle.nullDevice;p.standardError=handle ?? FileHandle.nullDevice
            defer{try? handle?.close()};try p.run();p.waitUntilExit()
            return .init(status:p.terminationStatus,output:"")
        }
        let pipe=Pipe();p.standardOutput=pipe;p.standardError=pipe
        try p.run();let data=pipe.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()
        let out=String(decoding:data,as:UTF8.self)
        if let log {try? FileManager.default.createDirectory(at:log.deletingLastPathComponent(),withIntermediateDirectories:true);try? out.write(to:log,atomically:true,encoding:.utf8)}
        return .init(status:p.terminationStatus,output:out)
    }
}
struct WineService:Sendable {
    var paths:AppPaths;var runner:any CommandRunning=NativeRunner()
    func command(_ args:[String],log:URL?=nil)throws->CommandResult {
        guard paths.wine.exists else{throw HelperError.message("CrossOver is unavailable. Open Connection setup to select or install it.")}
        let r=try runner.run(paths.wine,["--bottle",paths.bottleName]+args,log:log)
        return r
    }
    static func parseTaskList(_ text:String)->[ProcessEntry] {
        text.components(separatedBy:.newlines).compactMap{line in
            let cols=line.trimmingCharacters(in:.whitespacesAndNewlines).components(separatedBy:"\",\"")
            guard cols.count>=2,let pid=Int(cols[1].trimmingCharacters(in:CharacterSet(charactersIn:"\""))) else{return nil}
            return .init(image:cols[0].trimmingCharacters(in:CharacterSet(charactersIn:"\"")).lowercased(),pid:pid)
        }
    }
    func processes()throws->[ProcessEntry] {
        let r=try command(["--cx-app","tasklist.exe","--","/FO","CSV","/NH"])
        guard r.status==0 else{throw HelperError.message("Couldn’t check the running apps in the Manker game bottle. Open CrossOver and try again.")}
        let p=Self.parseTaskList(r.output)
        guard !p.isEmpty else{throw HelperError.message("CrossOver returned an unreadable process list. Launch was stopped to avoid opening duplicates.")}
        return p
    }
    func showSteam()throws->String {
        _ = try ensureSteam({_ in},silently:false)
        guard let exe=RuntimeEnvironment.steamEXE(in:paths.bottle) else{throw HelperError.message("Install Steam from Connection setup first.")}
        let result=try command(["--no-wait","--cx-app",paths.windows(exe),"--","steam://open/main"])
        guard result.status==0 else{throw HelperError.message("Steam’s window couldn’t be opened. Check Steam in CrossOver.")}
        return "Asked Steam to show its window. Check sign-in or updates there."
    }
    func ensureSteam(_ status:@Sendable (String)->Void,silently:Bool=true)throws->Bool {
        if try processes().contains(where:{$0.image=="steam.exe"}){status("Steam is already running");return false}
        let exe=RuntimeEnvironment.steamEXE(in:paths.bottle)
        guard let exe else{throw HelperError.message("Steam isn’t installed in the Manker game bottle. Install Steam into this bottle, or turn off Start Steam for this game.")}
        status("Starting Steam")
        let r=try command(["--no-wait","--cx-app",paths.windows(exe),"--"]+(silently ? ["-silent"]:[]))
        guard r.status==0 else{throw HelperError.message("Steam could not start. Open it in CrossOver, sign in, then retry.")}
        for _ in 0..<20 {if try processes().contains(where:{$0.image=="steam.exe"}){status("Steam started — sign in there if needed");return true};Thread.sleep(forTimeInterval:0.25)}
        throw HelperError.message("Steam hasn’t appeared yet. Check its window before trying again.")
    }
}
struct LaunchPlan:Sendable {var executable:URL;var originalScript:URL?;var generatedScript:URL?;var scriptText:String?;var arguments:[String];var backend:String;var flags:[String]}
struct LaunchBuilder {
    static func splitArguments(_ raw:String)throws->[String] {
        var args:[String]=[],token="",quote:Character?;var escaping=false;var started=false
        for c in raw {if escaping{token.append(c);escaping=false;started=true;continue};if c=="\\" && quote != "'"{escaping=true;started=true;continue};if let q=quote{if c==q{quote=nil}else{token.append(c)};started=true}else if c=="\"" || c=="'"{quote=c;started=true}else if c.isWhitespace{if started{args.append(token);token="";started=false}}else{token.append(c);started=true}}
        if escaping{token.append("\\")};guard quote==nil else{throw HelperError.message("Close the quotation mark in Extra arguments before launching.")};if started{args.append(token)};return args
    }
    static func make(_ g:Game,_ s:GameSettings,_ paths:AppPaths,location:Location?=nil)throws->LaunchPlan {
        var loc=location ?? g.primary;if !s.useScript{loc.launcher=nil};let flags=Profiles.flags(g,s)+(try splitArguments(s.extraArguments));var target=loc.exe;var generated:URL?;var text:String?
        if let bat=loc.launcher {
            let original=try String(contentsOf:bat,encoding:.utf8)
            // Only rewrite the exact static launch forms we understand. Keep the original intact.
            let forms=["start \"\" /wait \"%GAME_EXE%\"","start \"\" \"%GAME_EXE%\""]
            if let form=forms.first(where:original.contains),LibraryScanner.sameFile(LibraryScanner.scriptEXE(bat),loc.exe) {
                guard !flags.contains(where:{$0.rangeOfCharacter(from:CharacterSet(charactersIn:"&|<>^%!\r\n\"")) != nil}) else{throw HelperError.message("These extra arguments cannot be safely passed through this BAT. Choose the game EXE under Launch file, or remove shell punctuation.")}
                let suffix=flags.map{$0.contains(" ") ? "\""+$0+"\"":$0}.joined(separator:" ")
                text=original.replacingOccurrences(of:form,with:form+(suffix.isEmpty ? "":" "+suffix))
                target=bat.deletingLastPathComponent().appendingPathComponent("Manker-Launch.bat");generated=target
            } else if flags.isEmpty{target=bat}
            else {throw HelperError.message("This custom BAT cannot accept settings automatically. Select the game EXE under Launch file, or use an unmodified launch configuration.")}
        }
        var args=["--env","CX_GRAPHICS_BACKEND="+Profiles.backend(g,s),"--no-wait","--workdir",paths.windows(target.deletingLastPathComponent()),"--cx-app"]
        if ["bat","cmd"].contains(target.pathExtension.lowercased()){args += ["cmd.exe","--","/d","/c","call",paths.windows(target)]}
        else{args += [paths.windows(target),"--"]+flags}
        return .init(executable:loc.exe,originalScript:loc.launcher,generatedScript:generated,scriptText:text,arguments:args,backend:Profiles.backend(g,s),flags:flags)
    }
}
final class LaunchLock {
    private var fd:Int32 = -1
    init(_ path:URL)throws {fd=open(path.path,O_CREAT|O_RDWR,0o600);guard fd>=0 else{throw HelperError.message("Couldn’t create the Manker launch lock.")};guard flock(fd,LOCK_EX|LOCK_NB)==0 else{close(fd);fd = -1;throw HelperError.message("Another launch is being prepared. Wait for it to finish.")}}
    deinit {if fd>=0{flock(fd,LOCK_UN);close(fd)}}
}
struct GameLauncher:Sendable {
    var wine:WineService
    func launch(_ g:Game,_ s:GameSettings,location:Location?=nil,silentSteam:Bool=true,status:@escaping @Sendable (String)->Void)throws->String {
        let paths=wine.paths;guard paths.bottle.exists else{throw HelperError.message("The shared Manker game bottle is missing. Restore it in CrossOver before launching.")}
        let lock=try LaunchLock(paths.bottle.appendingPathComponent(".helper-launch.lock"));defer{withExtendedLifetime(lock){}}
        let active=try wine.processes();guard !active.contains(where:{g.fileNames.contains($0.image)}) else{throw HelperError.message(g.title+" is already running. Use Quit game before opening it again.")}
        let plan=try LaunchBuilder.make(g,s,paths,location:location)
        if s.manageSteam{_ = try wine.ensureSteam(status,silently:silentSteam)}
        if g.id=="yapyap" {
            let mode=s.display == .windowed ? "3":s.display == .borderless ? "1":"0"
            for n in ["Screenmanager Fullscreen mode_h3630240806","Screenmanager FullScreen Mode_h373993574","Screenmanager Fullscreen mode Default_h401710285"] {
                let r=try wine.command(["--cx-app","reg.exe","--","add","HKCU\\Software\\maisonbap\\YAPYAP","/v",n,"/t","REG_DWORD","/d",mode,"/f"]);guard r.status==0 else{throw HelperError.message("Couldn’t apply Yap Yap’s saved display mode.")}
            }
        }
        if let file=plan.generatedScript,let text=plan.scriptText{try text.write(to:file,atomically:true,encoding:.utf8)}
        status("Opening "+g.title)
        let r=try wine.command(plan.arguments,log:paths.support.appendingPathComponent("Logs/"+g.id+"-launch.log"))
        guard r.status==0 else{throw HelperError.message("CrossOver couldn’t start "+g.title+". Open the launch log from Game settings for details.")}
        for _ in 0..<20{if try wine.processes().contains(where:{g.fileNames.contains($0.image)}){return g.title+" is running"};Thread.sleep(forTimeInterval:0.25)}
        throw HelperError.message(g.title+" started, but its process exited or could not be detected. Check the game window and launch log.")
    }
    func stop(_ g:Game,force:Bool)throws->String {
        let matches=try wine.processes().filter{g.fileNames.contains($0.image)}
        guard !matches.isEmpty else{return g.title+" is already closed"}
        for p in matches {
            _ = try wine.command(["--cx-app","taskkill.exe","--"]+(force ? ["/F"]:[])+["/PID",String(p.pid),"/T"])
        }
        for _ in 0..<10{if try !wine.processes().contains(where:{g.fileNames.contains($0.image)}){return g.title+" closed; Steam stays open"};Thread.sleep(forTimeInterval:0.2)}
        return force ? "The game hasn’t closed yet. Open CrossOver’s Task Manager to inspect it.":"Close requested. Finish any in-game confirmation, or use Force Quit if it is stuck."
    }
}

extension GameSettings {
    enum CodingKeys:String,CodingKey {case graphics,fullscreenGraphics,display,resolution,quality,unityQualityName,useScript,singleThread,manageSteam,godotRenderer,audioBuffer,extraArguments}
    init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        self.init()
        graphics=(try? c.decode(Graphics.self,forKey:.graphics)) ?? .recommended
        fullscreenGraphics=(try? c.decode(Graphics.self,forKey:.fullscreenGraphics)) ?? .recommended
        display=(try? c.decode(DisplayMode.self,forKey:.display)) ?? .windowed
        resolution=(try? c.decode(String.self,forKey:.resolution)) ?? "Match preset"
        quality=(try? c.decode(QualityPreset.self,forKey:.quality)) ?? .automatic
        unityQualityName=(try? c.decode(String.self,forKey:.unityQualityName)) ?? ""
        useScript=(try? c.decode(Bool.self,forKey:.useScript)) ?? true
        singleThread=(try? c.decode(Bool.self,forKey:.singleThread)) ?? false
        manageSteam=(try? c.decode(Bool.self,forKey:.manageSteam)) ?? false
        godotRenderer=(try? c.decode(String.self,forKey:.godotRenderer)) ?? "Game default"
        audioBuffer=(try? c.decode(String.self,forKey:.audioBuffer)) ?? "Game default"
        extraArguments=(try? c.decode(String.self,forKey:.extraArguments)) ?? ""
    }
}

extension LibraryData {
    enum CodingKeys:String,CodingKey {case version,games,hidden,preferredSelection,keepSteamReady,silentSteam,watchFolder,autoImport,downloadSetupSeen,microphoneSetupSeen,lastArchiveScan,importedArchives,failedArchives}
    init(from decoder:Decoder)throws{let c=try decoder.container(keyedBy:CodingKeys.self);self.init();version=(try? c.decode(Int.self,forKey:.version)) ?? 2;games=(try? c.decode([String:SavedGame].self,forKey:.games)) ?? [:];hidden=(try? c.decode(Set<String>.self,forKey:.hidden)) ?? [];preferredSelection=try? c.decode(String.self,forKey:.preferredSelection);keepSteamReady=(try? c.decode(Bool.self,forKey:.keepSteamReady)) ?? false;silentSteam=(try? c.decode(Bool.self,forKey:.silentSteam)) ?? true;watchFolder=try? c.decode(String.self,forKey:.watchFolder);autoImport=(try? c.decode(Bool.self,forKey:.autoImport)) ?? false;downloadSetupSeen=(try? c.decode(Bool.self,forKey:.downloadSetupSeen)) ?? false;microphoneSetupSeen=(try? c.decode(Bool.self,forKey:.microphoneSetupSeen)) ?? false;lastArchiveScan=try? c.decode(Date.self,forKey:.lastArchiveScan);importedArchives=(try? c.decode([String:String].self,forKey:.importedArchives)) ?? [:];failedArchives=(try? c.decode([String:String].self,forKey:.failedArchives)) ?? [:]}
}
