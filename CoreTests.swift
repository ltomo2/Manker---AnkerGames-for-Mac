import Foundation

final class FakeRunner:CommandRunning,@unchecked Sendable {
    var calls:[[String]]=[];var taskReplies:[String];var index=0
    init(_ replies:[String]){taskReplies=replies}
    func run(_ exe:URL,_ args:[String],log:URL?)throws->CommandResult {
        calls.append(args)
        if args.contains("tasklist.exe"){let i=min(index,taskReplies.count-1);index += 1;return .init(status:0,output:taskReplies[i])}
        return .init(status:0,output:"")
    }
}
@main struct Tests {
    static func main()throws {
        var checks=0
        func check(_ value:Bool,_ message:String){precondition(value,message);checks += 1}
        let root=URL(fileURLWithPath:"/private/tmp").appendingPathComponent("anker-tests-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
        let paths=AppPaths(bottle:root,wine:URL(fileURLWithPath:"/usr/bin/true"),support:root.appendingPathComponent("support"))
        func file(_ relative:String,_ value:String="fixture")throws->URL{let u=root.appendingPathComponent(relative);try FileManager.default.createDirectory(at:u.deletingLastPathComponent(),withIntermediateDirectories:true);try value.write(to:u,atomically:true,encoding:.utf8);return u}
        let exe=try file("drive_c/Games/Ghost-Janitors-AnkerGames/Ghost Janitors/Ghost Janitors.exe")
        _=try file("drive_c/Games/Ghost-Janitors-AnkerGames/Ghost Janitors/UnityPlayer.dll")
        let duplicate=try file("drive_c/Games/Ghost Janitors/Ghost Janitors.exe")
        _=try file("drive_c/Games/Ghost Janitors/UnityPlayer.dll")
        _=try file("drive_c/Games/Ghost Janitors/UnityCrashHandler64.exe")
        let script="@echo off\nset \"GAME_DIR=%SCRIPT_DIR%\\Ghost Janitors\"\nset \"GAME_EXE=%GAME_DIR%\\Ghost Janitors.exe\"\nstart \"\" \"%GAME_EXE%\"\n"
        let bat=try file("drive_c/Games/Ghost-Janitors-AnkerGames/Run Me!.bat",script)
        _=try file("drive_c/Games/Ghost-Janitors-AnkerGames/AnkerHelper-Launch.bat",script)
        let scan=try LibraryScanner.scan(paths.games)
        check(scan.games.count==1,"BAT, EXE and duplicate installation must be one game")
        let g=scan.games[0]
        check(g.locations.count==2,"Keep both installation locations")
        check(g.primary.launcher==bat,"Prefer original supplied BAT")
        check(g.primary.exe==exe,"Original BAT chooses matching game EXE")
        check(scan.duplicateLocations==1,"Report grouped duplicate folders")
        check(duplicate.exists,"Scanning must never delete duplicate files")
        check(LibraryScanner.sameFile(LibraryScanner.scriptEXE(bat),exe),"Read BAT paths with spaces")
        var s=Profiles.settings(g)
        check(s.singleThread,"Use verified Unity workaround for Ghost")
        check(Profiles.backend(g,s)=="dxmt","Ghost windowed recommendation")
        s.display = .fullscreen
        check(Profiles.backend(g,s)=="d3dmetal","Ghost fullscreen recommendation")
        let plan=try LaunchBuilder.make(g,s,paths)
        check(plan.flags.contains("-force-gfx-direct"),"Apply enabled Unity rendering option")
        check(plan.scriptText?.contains("start \"\" \"%GAME_EXE%\" -screen-fullscreen 1")==true,"Non-wait BAT receives fullscreen settings")
        check(try String(contentsOf:bat,encoding:.utf8)==script,"Original BAT unchanged")
        s.singleThread=false;s.useScript=false
        let noThread=try LaunchBuilder.make(g,s,paths)
        check(!noThread.flags.contains("-force-gfx-direct"),"Turning off option really removes flag")
        check(noThread.generatedScript==nil && noThread.arguments.contains("--"),"Direct EXE uses application-argument separator")
        s.extraArguments="-test \"hello world\""
        check(try LaunchBuilder.splitArguments(s.extraArguments)==["-test","hello world"],"Quoted argument parsing")
        s.useScript=true;s.extraArguments="-foo & bar"
        do{_ = try LaunchBuilder.make(g,s,paths);fatalError("Unsafe BAT punctuation accepted")}catch{checks += 1}
        let godotExe=try file("drive_c/Games/Other/My Game.exe","different")
        _=try file("drive_c/Games/Other/My Game.pck")
        let godot=Game(id:"testgodot",title:"My Game",engine:.godot,locations:[.init(root:godotExe.deletingLastPathComponent(),exe:godotExe,launcher:nil,processNames:["My Game.exe"])],appID:nil,subtitle:"",symbol:"")
        var godotSettings=GameSettings();godotSettings.singleThread=true
        check(!Profiles.flags(godot,godotSettings).contains("-force-gfx-direct"),"Never send Unity flag to Godot")
        check(Profiles.flags(godot,godotSettings).contains("--windowed"),"Godot uses its own display syntax")
        godotSettings.godotRenderer="gl_compatibility";godotSettings.audioBuffer="60 ms"
        check(Profiles.flags(godot,godotSettings).contains("gl_compatibility"),"Godot renderer is editable")
        check(Profiles.flags(godot,godotSettings).contains("--audio-output-latency") && Profiles.flags(godot,godotSettings).contains("60"),"Godot audio buffer is editable")
        let tasks="\"services.exe\",\"52\",\"Console\",\"1\",\"0 K\"\n\"steam.exe\",\"244\",\"Console\",\"1\",\"0 K\"\n"
        check(WineService.parseTaskList(tasks).count==2,"Parse real Wine tasklist CSV")
        let already=FakeRunner([tasks]);let service=WineService(paths:paths,runner:already)
        check(try service.ensureSteam{_ in}==false,"Reuse running Steam")
        check(!already.calls.contains{args in args.contains{ $0.lowercased().hasSuffix("\\steam.exe") }},"No start command when Steam is running")
        _=try file("drive_c/Program Files (x86)/Steam/steam.exe")
        let uiRunner=FakeRunner([tasks]);_ = try WineService(paths:paths,runner:uiRunner).showSteam()
        check(uiRunner.calls.filter{$0.contains("steam://open/main")}.count==1,"Show Steam requests the existing client window")
        check(!uiRunner.calls.contains{$0.contains("-silent")},"Explicitly opening Steam never hides its window")
        let absent=FakeRunner(["\"services.exe\",\"52\",\"Console\",\"1\",\"0 K\"",tasks])
        check(try WineService(paths:paths,runner:absent).ensureSteam{_ in},"Start absent Steam")
        check(absent.calls.filter{args in args.contains{$0.lowercased().hasSuffix("\\steam.exe")}}.count==1,"Start Steam exactly once")
        let active=FakeRunner([tasks+"\"ghost janitors.exe\",\"500\",\"Console\",\"1\",\"0 K\"\n"])
        do{_ = try GameLauncher(wine:.init(paths:paths,runner:active)).launch(g,Profiles.settings(g)){_ in};fatalError("Duplicate launched")}catch{checks += 1}
        check(active.calls.count==1,"Duplicate guard must run before any launch or Steam start")
        let lock=try LaunchLock(root.appendingPathComponent("lock"));withExtendedLifetime(lock){do{_ = try LaunchLock(root.appendingPathComponent("lock"));fatalError("Concurrent lock acquired")}catch{checks += 1}}
        check(HardwareProfile(chip:"Apple M5 Pro",memoryGB:24,cores:16).recommended == .high,"Auto recommends High for a Pro Mac with sufficient memory")
        check(HardwareProfile(chip:"Apple M1",memoryGB:8,cores:8).recommended == .low,"Auto lowers demand for an 8GB Mac")
        s.quality = .low;s.singleThread=true;s.extraArguments=""
        check(QualityPresets.flags(g,s)==["-screen-quality","Low"],"Unity preset uses actual verified quality name")
        s.quality = .ultra
        check(QualityPresets.flags(g,s)==["-screen-quality","Ultra"],"Ultra is a real Unity quality level")
        godotSettings.quality = .basic
        check(QualityPresets.flags(godot,godotSettings)==["--max-fps","30"],"Basic Godot preset caps frames")
        let legacy=try JSONDecoder().decode(GameSettings.self,from:Data("{\"graphics\":\"DXMT\",\"singleThread\":true}".utf8))
        check(legacy.graphics == .dxmt && legacy.singleThread && legacy.quality == .automatic,"Upgrading settings preserves existing choices and fills new defaults")
        let began=Date();_ = try NativeRunner().run(URL(fileURLWithPath:"/bin/sh"),["-c","(sleep 2) & exit 0","--no-wait"],log:nil)
        check(Date().timeIntervalSince(began)<1.6,"Detached apps must not block waiting for inherited output handles")
        check(absent.calls.contains{args in args.contains("-silent")},"New Steam starts use silent mode")
        let oldLibrary=try JSONDecoder().decode(LibraryData.self,from:Data("{\"version\":2,\"games\":{}}".utf8))
        check(!oldLibrary.keepSteamReady && oldLibrary.silentSteam,"New background preferences migrate safely without enabling keep-alive")
        let saved=LibraryData(games:[g.id:.init(settings:Profiles.settings(g),favorite:true,lastPlayed:Date(),launches:3,selectedLocation:exe.path)])
        let restored=try JSONDecoder().decode(LibraryData.self,from:JSONEncoder().encode(saved))
        check(restored.games[g.id]?.settings==Profiles.settings(g) && restored.games[g.id]?.favorite==true,"Settings and favorites survive persistence")
        if CommandLine.arguments.contains("--live-catalog"){
            let real=try LibraryScanner.scan(AppPaths.live.games)
            check(real.games.count==5,"Live installed library should show five unique games")
            for game in real.games{print("\(game.title) | \(game.engine.rawValue) | \(game.locations.count) installation(s) | Steam: \(Profiles.settings(game).manageSteam)")}
            check(real.games.first{$0.id=="ghostjanitors"}?.locations.count==2,"Live Ghost duplicate grouped")
            print("Supporting files hidden: \(real.hiddenFileCount)")
        }
        print("PASS: \(checks) checks")
    }
}
